#!/bin/bash
# Helpers for the offline test suite. Sourced by run_tests.sh.
#
# Every test runs in its own sandbox: a copy of the repo scripts plus a fake
# STEAM_HOME under a temp dir. External tools (steamcmd, wget, curl, runuser,
# apt-get, ufw, ...) are replaced by stubs from tests/stubs that log their
# arguments to $TEST_LOG/<tool>.log. Nothing touches the real /opt/steamcmd.

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_REPO="$(cd "$TESTS_DIR/.." && pwd)"
STUBS_DIR="$TESTS_DIR/stubs"
SKIP_STATUS=200

# ---------------------------------------------------------------- results

fail() {
    printf '    FAIL: %s\n' "$*" >&2
    if [[ -n "${output+x}" ]]; then
        printf '    --- last command output (exit %s) ---\n' "${status:-?}" >&2
        printf '%s\n' "$output" | sed 's/^/    | /' >&2
    fi
    exit 1
}

skip() {
    printf '    SKIP: %s\n' "$*"
    exit "$SKIP_STATUS"
}

# run <cmd...>: run a command, capture stdout+stderr in $output and the exit
# code in $status. Never aborts the test.
run() {
    set +e
    output="$("$@" 2>&1)"
    status=$?
    set -e
}

# ---------------------------------------------------------------- asserts

assert_success() { [[ "$status" -eq 0 ]] || fail "expected success, got exit $status"; }
assert_failure() { [[ "$status" -ne 0 ]] || fail "expected failure, got exit 0"; }
assert_status() { [[ "$status" -eq "$1" ]] || fail "expected exit $1, got $status"; }

assert_eq() { # <expected> <actual> [message]
    [[ "$1" == "$2" ]] || fail "${3:-values differ}: expected '$1', got '$2'"
}

assert_output_contains() {
    [[ "$output" == *"$1"* ]] || fail "output does not contain '$1'"
}

assert_output_not_contains() {
    [[ "$output" != *"$1"* ]] || fail "output unexpectedly contains '$1'"
}

assert_file_exists() { [[ -e "$1" ]] || fail "missing file: $1"; }
assert_file_missing() { [[ ! -e "$1" ]] || fail "file should not exist: $1"; }

assert_file_contains() { # <file> <text>
    [[ -f "$1" ]] || fail "missing file: $1"
    grep -qF -- "$2" "$1" || fail "$1 does not contain '$2'. Content:"$'\n'"$(cat "$1")"
}

assert_file_not_contains() { # <file> <text>
    [[ -f "$1" ]] || return 0
    ! grep -qF -- "$2" "$1" || fail "$1 unexpectedly contains '$2'"
}

# Stub call logs ------------------------------------------------------------

stub_log() { echo "$TEST_LOG/$1.log"; }

assert_called() { # <tool> <text>
    assert_file_contains "$(stub_log "$1")" "$2"
}

assert_not_called() { # <tool> [text]
    local log
    log="$(stub_log "$1")"
    if [[ $# -eq 1 ]]; then
        [[ ! -s "$log" ]] || fail "$1 should not have been called. Calls:"$'\n'"$(cat "$log")"
    else
        assert_file_not_contains "$log" "$2"
    fi
}

call_count() { # <tool>
    local log
    log="$(stub_log "$1")"
    if [[ -f "$log" ]]; then wc -l < "$log" | tr -d ' '; else echo 0; fi
}

# ---------------------------------------------------------------- requirements

require_root() {
    [[ "$(id -u)" -eq 0 ]] || skip "needs root (run inside the Docker container)"
}

require_container() {
    [[ -f /.dockerenv ]] || skip "only runs inside the Docker container (changes system files)"
}

require_cmd() {
    local c
    for c in "$@"; do
        command -v "$c" >/dev/null 2>&1 || skip "needs '$c'"
    done
}

# A second, existing user to test the runuser path (root inside the container).
require_other_steam_user() {
    [[ "$(id -u)" -eq 0 ]] && id steamcmd >/dev/null 2>&1 && command -v getent >/dev/null 2>&1 \
        || skip "needs root and a 'steamcmd' user (run inside the Docker container)"
    export STEAM_USER=steamcmd
}

# ---------------------------------------------------------------- sandbox

setup_sandbox() {
    SANDBOX="$(mktemp -d "${TMPDIR:-/tmp}/l4d2-test.XXXXXX")"
    REPO="$SANDBOX/repo"
    mkdir -p "$REPO" "$SANDBOX/log" "$SANDBOX/fixtures" "$SANDBOX/bin"
    cp -r "$SOURCE_REPO/scripts" "$SOURCE_REPO/bundles" "$SOURCE_REPO/admin_simple.ini" "$REPO/"

    # Values injected by docker compose (env_file) must not leak into tests.
    local v
    for v in SERVER_NAME RCON_PASSWORD SERVER_PORT TV_PORT MAP SURVIVOR_LIMIT TZ \
             STEAM_USER STEAM_HOME L4D2_HOME STEAMCMD \
             WGET_FAIL SPCOMP_FAIL STEAMCMD_FAIL CURL_RESPONSE CURL_FAIL; do
        unset "$v"
    done

    export STEAM_HOME="$SANDBOX/steam"
    export STEAMCMD="$STUBS_DIR/steamcmd"
    export TEST_LOG="$SANDBOX/log"
    export FIXTURES="$SANDBOX/fixtures"
    export PATH="$SANDBOX/bin:$STUBS_DIR:$PATH"
    # Run as the steam user ourselves unless a test opts into the runuser path.
    STEAM_USER="$(id -un)"
    export STEAM_USER

    L4D2_HOME="$STEAM_HOME/l4d2_server"
    GAME_DIR="$L4D2_HOME/left4dead2"
}

teardown_sandbox() {
    if [[ -n "${KEEP_SANDBOX:-}" ]]; then
        echo "    sandbox kept: $SANDBOX"
        return
    fi
    if [[ -n "${SANDBOX:-}" && "$SANDBOX" == */l4d2-test.* && -d "$SANDBOX" ]]; then
        rm -rf -- "$SANDBOX"
    fi
}

# Replace a repo script in the sandbox with a stub that logs its arguments
# to $TEST_LOG/<name>.log and exits with <exit-code>.
stub_repo_script() { # <script-name> [exit-code]
    local name="$1" code="${2:-0}"
    cat > "$REPO/scripts/$name" <<EOF
#!/bin/bash
echo "\$*" >> "\$TEST_LOG/$name.log"
exit $code
EOF
    chmod +x "$REPO/scripts/$name"
}

# Fake `id` that reports the given uid for `id -u` (other forms pass through).
fake_uid() { # <uid>
    local real_id
    real_id="$(command -v id)"
    cat > "$SANDBOX/bin/id" <<EOF
#!/bin/bash
if [[ "\$*" == "-u" ]]; then echo $1; else exec "$real_id" "\$@"; fi
EOF
    chmod +x "$SANDBOX/bin/id"
}

# Pretend the game is installed: srcds_run stub + cfg dir.
fake_installed_server() {
    mkdir -p "$GAME_DIR/cfg" "$GAME_DIR/addons"
    cp "$STUBS_DIR/srcds_run" "$L4D2_HOME/srcds_run"
    chmod +x "$L4D2_HOME/srcds_run"
}

# Build the tarballs the wget stub serves.
make_fixtures() {
    local d="$SANDBOX/fixture-src"

    mkdir -p "$d/metamod/addons/metamod"
    echo '"Plugin" { "file" "../left4dead2/addons/metamod/bin/server" }' > "$d/metamod/addons/metamod.vdf"
    tar -czf "$FIXTURES/metamod.tar.gz" -C "$d/metamod" addons

    mkdir -p "$d/sourcemod/addons/sourcemod/scripting/include" "$d/sourcemod/addons/sourcemod/plugins"
    cp "$STUBS_DIR/spcomp" "$d/sourcemod/addons/sourcemod/scripting/spcomp"
    chmod +x "$d/sourcemod/addons/sourcemod/scripting/spcomp"
    echo '// sourcemod include' > "$d/sourcemod/addons/sourcemod/scripting/include/sourcemod.inc"
    tar -czf "$FIXTURES/sourcemod.tar.gz" -C "$d/sourcemod" addons

    mkdir -p "$d/l4dtoolz/addons/metamod" "$d/l4dtoolz/addons/l4dtoolz"
    echo '"Metamod Plugin" { "file" "addons/l4dtoolz/l4dtoolz_mm" }' > "$d/l4dtoolz/addons/metamod/l4dtoolz.vdf"
    echo 'binary' > "$d/l4dtoolz/addons/l4dtoolz/l4dtoolz_mm_i486.so"
    tar -czf "$FIXTURES/l4dtoolz.tar.gz" -C "$d/l4dtoolz" addons

    echo '// l4d_superversus.sp source' > "$FIXTURES/l4d_superversus.sp"
}
