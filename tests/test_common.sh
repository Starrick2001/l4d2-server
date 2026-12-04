#!/bin/bash
# Tests for scripts/common.sh: defaults, validation, .env loading, as_steam, sync_workshop.

# Source common.sh in a fresh shell and run a snippet.
with_common() { # <snippet>
    run bash -c ". '$REPO/scripts/common.sh' && $1"
}

test_common_defaults() {
    with_common 'echo "$SERVER_NAME|$SERVER_PORT|$TV_PORT|$MAP|$SURVIVOR_LIMIT|$TZ|$RCON_PASSWORD"'
    assert_success
    assert_eq "L4D2 Server|27016|27020|c2m1_highway|5|Asia/Ho_Chi_Minh|" "$output"
}

test_common_derived_paths() {
    with_common 'echo "$L4D2_HOME|$GAME_DIR|$WORKSHOP_DIR|$INSTALL_MARKER|$REPO_DIR"'
    assert_success
    assert_eq "$L4D2_HOME|$GAME_DIR|$GAME_DIR/addons/workshop|$L4D2_HOME/.install-complete|$REPO" "$output"
}

test_common_steamcmd_default_path() {
    unset STEAMCMD
    with_common 'echo "$STEAMCMD"'
    assert_success
    assert_eq "/usr/games/steamcmd" "$output"
}

test_common_accepts_survivor_limit_5_to_8() {
    local n
    for n in 5 6 7 8; do
        SURVIVOR_LIMIT=$n with_common 'echo "$SURVIVOR_LIMIT"'
        assert_success
        assert_eq "$n" "$output"
    done
}

test_common_rejects_survivor_limit_out_of_range() {
    local n
    for n in 0 4 9 16; do
        SURVIVOR_LIMIT=$n with_common 'true'
        assert_failure
        assert_output_contains "SURVIVOR_LIMIT must be between 5 and 8"
    done
}

test_common_rejects_non_numeric_values() {
    SURVIVOR_LIMIT=five with_common 'true'
    assert_failure
    assert_output_contains "SURVIVOR_LIMIT must be a number"

    SERVER_PORT=abc with_common 'true'
    assert_failure
    assert_output_contains "SERVER_PORT must be a number"

    TV_PORT=27a with_common 'true'
    assert_failure
    assert_output_contains "TV_PORT must be a number"
}

test_common_loads_dotenv() {
    cat > "$REPO/.env" <<'EOF'
SERVER_NAME="My Coop Server"
RCON_PASSWORD=s3cret
SERVER_PORT=27100
SURVIVOR_LIMIT=7
EOF
    with_common 'echo "$SERVER_NAME|$RCON_PASSWORD|$SERVER_PORT|$SURVIVOR_LIMIT"'
    assert_success
    assert_eq "My Coop Server|s3cret|27100|7" "$output"
}

test_common_dotenv_overrides_environment() {
    echo "SURVIVOR_LIMIT=7" > "$REPO/.env"
    SURVIVOR_LIMIT=6 with_common 'echo "$SURVIVOR_LIMIT"'
    assert_success
    assert_eq "7" "$output"
}

test_common_invalid_dotenv_value_is_rejected() {
    echo "SURVIVOR_LIMIT=12" > "$REPO/.env"
    with_common 'true'
    assert_failure
    assert_output_contains "SURVIVOR_LIMIT must be between 5 and 8"
}

test_common_as_steam_runs_directly_for_current_user() {
    with_common 'as_steam echo hello'
    assert_success
    assert_eq "hello" "$output"
    assert_not_called runuser
}

test_common_as_steam_uses_runuser_with_home() {
    require_other_steam_user
    with_common 'as_steam echo hello'
    assert_success
    assert_eq "hello" "$output"
    assert_called runuser "-u steamcmd -- env HOME=$(getent passwd steamcmd | cut -d: -f6) echo hello"
}

test_common_sync_workshop_parses_list() {
    stub_repo_script download_plugin.sh
    printf '# header comment\n\n123\n  456  \n789 # inline comment\n321\r\n   # indented comment\n555' \
        > "$REPO/scripts/workshop_addons.txt"
    with_common 'sync_workshop'
    assert_success
    assert_eq "123 456 789 321 555" "$(tr '\n' ' ' < "$(stub_log download_plugin.sh)" | sed 's/ $//')"
}

test_common_sync_workshop_continues_after_failure() {
    stub_repo_script download_plugin.sh 1
    printf '111\n222\n' > "$REPO/scripts/workshop_addons.txt"
    with_common 'sync_workshop'
    assert_success
    assert_output_contains "WARNING: workshop addon 111 could not be downloaded"
    assert_output_contains "WARNING: workshop addon 222 could not be downloaded"
    assert_eq "2" "$(call_count download_plugin.sh)"
}

test_common_sync_workshop_without_list_is_noop() {
    stub_repo_script download_plugin.sh
    rm -f "$REPO/scripts/workshop_addons.txt"
    with_common 'sync_workshop'
    assert_success
    assert_not_called download_plugin.sh
}

test_common_shipped_workshop_list_has_no_ids() {
    stub_repo_script download_plugin.sh
    with_common 'sync_workshop'
    assert_success
    assert_not_called download_plugin.sh
}
