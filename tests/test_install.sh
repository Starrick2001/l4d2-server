#!/bin/bash
# Tests for scripts/install_l4d2_server.sh. Downloads are served by the wget
# stub from fixtures built by make_fixtures; steamcmd is a stub.

install_server() { run bash "$REPO/scripts/install_l4d2_server.sh" "$@"; }

setup_install() {
    require_root
    make_fixtures
}

# ---------------------------------------------------------------- arguments

test_install_requires_root() {
    fake_uid 1000
    install_server --game-only
    assert_failure
    assert_output_contains "run as root"
    assert_not_called steamcmd
}

test_install_rejects_unknown_option() {
    fake_uid 0
    install_server --bogus
    assert_failure
    assert_output_contains "unknown option '--bogus'"
    assert_not_called steamcmd
    assert_not_called apt-get
}

# ---------------------------------------------------------------- --game-only

test_install_game_downloads_windows_then_linux() {
    setup_install
    install_server --game-only
    assert_success
    assert_eq "2" "$(call_count steamcmd)" "steamcmd calls"
    local first second
    first="$(sed -n 1p "$(stub_log steamcmd)")"
    second="$(sed -n 2p "$(stub_log steamcmd)")"
    assert_eq "+@sSteamCmdForcePlatformType windows +force_install_dir $L4D2_HOME +login anonymous +app_update 222860 validate +quit" "$first"
    assert_eq "+@sSteamCmdForcePlatformType linux +force_install_dir $L4D2_HOME +login anonymous +app_update 222860 validate +quit" "$second"
    assert_file_exists "$L4D2_HOME/srcds_run"
}

test_install_game_installs_mods() {
    setup_install
    install_server --game-only
    assert_success
    assert_file_exists "$GAME_DIR/addons/metamod.vdf"
    assert_file_exists "$GAME_DIR/addons/sourcemod/scripting/spcomp"
    assert_file_exists "$GAME_DIR/addons/metamod/l4dtoolz.vdf"
    assert_file_exists "$GAME_DIR/addons/l4dtoolz/l4dtoolz_mm_i486.so"
    assert_called wget "https://github.com/alliedmodders/metamod-source/releases/download/1.12.0.1225/mmsource-1.12.0-git1225-linux.tar.gz"
    assert_called wget "https://github.com/alliedmodders/sourcemod/releases/download/1.12.0.7250/sourcemod-1.12.0-git7250-linux.tar.gz"
    assert_called wget "https://github.com/Accelerator74/l4dtoolz/releases/download/2.2.0/"
    assert_not_called wget "mmsdrop"
    assert_not_called wget "smdrop"
}

test_install_game_compiles_superversus() {
    setup_install
    install_server --game-only
    assert_success
    assert_called wget "https://forums.alliedmods.net/attachment.php?attachmentid=54755"
    assert_called spcomp "-i $GAME_DIR/addons/sourcemod/scripting/include"
    assert_eq "COMPILED" "$(cat "$GAME_DIR/addons/sourcemod/plugins/l4d_superversus.smx")"
    assert_file_exists "$GAME_DIR/addons/sourcemod/scripting/l4d_superversus.sp"
}

test_install_game_writes_version_markers() {
    setup_install
    install_server --game-only
    assert_success
    assert_eq "1.12.0-git1225" "$(cat "$L4D2_HOME/.versions/metamod")"
    assert_eq "1.12.0-git7250" "$(cat "$L4D2_HOME/.versions/sourcemod")"
    assert_eq "2.2.0" "$(cat "$L4D2_HOME/.versions/l4dtoolz")"
    assert_eq "1.5.4" "$(cat "$L4D2_HOME/.versions/superversus")"
}

test_install_game_installs_configs() {
    setup_install
    install_server --game-only
    assert_success
    local admins="$GAME_DIR/addons/sourcemod/configs/admins_simple.ini"
    cmp -s "$REPO/admin_simple.ini" "$admins" || fail "admins_simple.ini differs from admin_simple.ini"
    assert_eq "640" "$(stat -c %a "$admins")" "admins_simple.ini mode"
    [[ -L "$GAME_DIR/cfg/server.cfg" ]] || fail "cfg/server.cfg is not a symlink"
    assert_eq "$REPO/scripts/server.cfg" "$(readlink "$GAME_DIR/cfg/server.cfg")"
    assert_file_missing "$GAME_DIR/cfg/sourcemod/l4d_superversus.cfg"
}

test_install_game_sets_ownership_and_marker() {
    setup_install
    require_other_steam_user
    install_server --game-only
    assert_success
    assert_file_exists "$L4D2_HOME/.install-complete"
    local f
    for f in "$L4D2_HOME/.install-complete" "$GAME_DIR/addons/metamod.vdf" \
             "$GAME_DIR/addons/sourcemod/plugins/l4d_superversus.smx" "$L4D2_HOME/.versions/sourcemod"; do
        assert_eq "steamcmd" "$(stat -c %U "$f")" "owner of $f"
    done
    assert_called runuser "-u steamcmd -- env HOME="
}

test_install_game_does_not_touch_system() {
    setup_install
    install_server --game-only
    assert_success
    assert_not_called apt-get
    assert_not_called dpkg
    assert_not_called ufw
}

test_install_game_syncs_workshop() {
    setup_install
    stub_repo_script download_plugin.sh
    printf '111\n222\n' > "$REPO/scripts/workshop_addons.txt"
    install_server --game-only
    assert_success
    assert_eq "2" "$(call_count download_plugin.sh)"
    assert_called download_plugin.sh "111"
    assert_called download_plugin.sh "222"
}

# ---------------------------------------------------------------- re-runs

test_install_rerun_skips_installed_mods() {
    setup_install
    install_server --game-only
    assert_success
    local downloads_before
    downloads_before="$(call_count wget)"

    install_server --game-only
    assert_success
    assert_eq "$downloads_before" "$(call_count wget)" "wget calls after re-run"
    assert_output_contains "Metamod:Source 1.12.0-git1225 already installed"
    assert_output_contains "SourceMod 1.12.0-git7250 already installed"
    assert_output_contains "L4DToolZ 2.2.0 already installed"
    assert_output_contains "SuperVersus 1.5.4 already installed"
    # Game files are still validated/updated on every run.
    assert_eq "4" "$(call_count steamcmd)" "steamcmd calls after re-run"
}

test_install_rerun_upgrades_changed_version() {
    setup_install
    install_server --game-only
    assert_success
    echo "1.11.0-old" > "$L4D2_HOME/.versions/sourcemod"
    : > "$(stub_log wget)"

    install_server --game-only
    assert_success
    assert_called wget "sourcemod-1.12.0-git7250-linux.tar.gz"
    assert_not_called wget "mmsource"
    assert_eq "1.12.0-git7250" "$(cat "$L4D2_HOME/.versions/sourcemod")"
}

# ---------------------------------------------------------------- fallbacks & failures

test_install_sourcemod_falls_back_to_drop() {
    setup_install
    export WGET_FAIL='*github.com/alliedmodders/sourcemod/*'
    install_server --game-only
    assert_success
    assert_output_contains "WARNING: download failed"
    assert_called wget "https://sm.alliedmods.net/smdrop/1.12/sourcemod-latest-linux"
    assert_called wget "https://sm.alliedmods.net/smdrop/1.12/sourcemod-1.12.0-git9999-linux.tar.gz"
    assert_file_exists "$GAME_DIR/addons/sourcemod/scripting/spcomp"
}

test_install_metamod_falls_back_to_drop() {
    setup_install
    export WGET_FAIL='*github.com/alliedmodders/metamod-source/*'
    install_server --game-only
    assert_success
    assert_called wget "https://mms.alliedmods.net/mmsdrop/1.12/mmsource-latest-linux"
    assert_called wget "https://mms.alliedmods.net/mmsdrop/1.12/mmsource-1.12.0-git9999-linux.tar.gz"
    assert_file_exists "$GAME_DIR/addons/metamod.vdf"
}

test_install_fails_when_primary_and_fallback_fail() {
    setup_install
    export WGET_FAIL='*sourcemod*'
    install_server --game-only
    assert_failure
    assert_output_contains "could not resolve latest build from https://sm.alliedmods.net/smdrop/1.12/sourcemod-latest-linux"
    assert_file_missing "$L4D2_HOME/.install-complete"
    assert_file_missing "$L4D2_HOME/.versions/sourcemod"
}

test_install_superversus_uses_bundle_when_compile_fails() {
    setup_install
    export SPCOMP_FAIL=1
    install_server --game-only
    assert_success
    assert_output_contains "using bundled l4d_superversus.smx"
    cmp -s "$REPO/bundles/l4d_superversus.smx" "$GAME_DIR/addons/sourcemod/plugins/l4d_superversus.smx" \
        || fail "installed plugin is not the bundled one"
    assert_file_missing "$GAME_DIR/addons/sourcemod/scripting/l4d_superversus.sp"
}

test_install_superversus_uses_bundle_when_download_fails() {
    setup_install
    export WGET_FAIL='*attachment.php*'
    install_server --game-only
    assert_success
    assert_output_contains "using bundled l4d_superversus.smx"
    assert_not_called spcomp
    cmp -s "$REPO/bundles/l4d_superversus.smx" "$GAME_DIR/addons/sourcemod/plugins/l4d_superversus.smx" \
        || fail "installed plugin is not the bundled one"
}

test_install_fails_without_bundle_when_compile_fails() {
    setup_install
    export SPCOMP_FAIL=1
    rm "$REPO/bundles/l4d_superversus.smx"
    install_server --game-only
    assert_failure
    assert_output_contains "bundled SuperVersus plugin is missing or empty"
    assert_file_missing "$L4D2_HOME/.install-complete"
}

test_install_fails_when_l4dtoolz_vdf_missing() {
    setup_install
    local d="$SANDBOX/broken-l4dtoolz"
    mkdir -p "$d/addons/l4dtoolz"
    echo binary > "$d/addons/l4dtoolz/l4dtoolz_mm_i486.so"
    tar -czf "$FIXTURES/l4dtoolz.tar.gz" -C "$d" addons
    install_server --game-only
    assert_failure
    assert_output_contains "l4dtoolz.vdf not found"
    assert_file_missing "$L4D2_HOME/.versions/l4dtoolz"
    assert_file_missing "$L4D2_HOME/.install-complete"
}

test_install_fails_when_admin_file_missing() {
    setup_install
    rm "$REPO/admin_simple.ini"
    install_server --game-only
    assert_failure
    assert_output_contains "SourceMod admin configuration not found"
    assert_file_missing "$L4D2_HOME/.install-complete"
}

test_install_fails_when_steamcmd_fails() {
    setup_install
    export STEAMCMD_FAIL=1
    install_server --game-only
    assert_failure
    assert_not_called wget
    assert_file_missing "$L4D2_HOME/.install-complete"
}

# ---------------------------------------------------------------- system phases (container only)

test_install_deps_only_installs_packages() {
    setup_install
    require_container
    install_server --deps-only
    assert_success
    assert_called dpkg "--add-architecture i386"
    assert_called add-apt-repository "-y multiverse"
    local pkg
    for pkg in jq steamcmd lib32gcc-s1 libc6:i386 gcc-multilib vim curl wget unzip ca-certificates locales; do
        assert_called apt-get "$pkg"
    done
    assert_called locale-gen "en_US.UTF-8"
    assert_not_called steamcmd
    assert_not_called wget
    assert_not_called ufw
    assert_file_missing "$L4D2_HOME/.install-complete"
}

test_install_full_configures_firewall() {
    setup_install
    require_container
    export SERVER_PORT=27100 TV_PORT=27200
    install_server
    assert_success
    assert_called apt-get "jq"
    assert_eq "2" "$(call_count steamcmd)"
    assert_eq "allow 27100/tcp allow 27100/udp allow 27200/tcp allow 27200/udp" \
        "$(tr '\n' ' ' < "$(stub_log ufw)" | sed 's/ $//')" "ufw rules"
    assert_file_exists "$L4D2_HOME/.install-complete"
}
