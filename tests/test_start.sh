#!/bin/bash
# Tests for scripts/start_l4d2_server.sh and the server.cfg it relies on.

start_server() { run bash "$REPO/scripts/start_l4d2_server.sh"; }

test_start_fails_without_server_install() {
    export RCON_PASSWORD=secret
    start_server
    assert_failure
    assert_output_contains "L4D2 server not found"
    assert_file_missing "$TEST_LOG/srcds_run.log"
}

test_start_requires_rcon_password() {
    fake_installed_server
    start_server
    assert_failure
    assert_output_contains "RCON_PASSWORD is not set"
    assert_file_missing "$TEST_LOG/srcds_run.log"
}

test_start_rejects_double_quotes_in_cfg_values() {
    fake_installed_server
    export RCON_PASSWORD=secret
    SERVER_NAME='bad"name' start_server
    assert_failure
    assert_output_contains "SERVER_NAME must not contain double quotes"

    RCON_PASSWORD='pa"ss' start_server
    assert_failure
    assert_output_contains "RCON_PASSWORD must not contain double quotes"
}

test_start_launch_arguments_defaults() {
    fake_installed_server
    export RCON_PASSWORD=secret
    start_server
    assert_success
    assert_eq "-game left4dead2 -console -nomaster -maxplayers 5 +ip 0.0.0.0 +hostport 27016 +tv_port 27020 +map c2m1_highway" \
        "$(cat "$TEST_LOG/srcds_run.log")" "srcds_run arguments"
}

test_start_launch_arguments_from_env() {
    fake_installed_server
    export RCON_PASSWORD=secret SERVER_PORT=27100 TV_PORT=27200 MAP=c1m1_hotel SURVIVOR_LIMIT=8
    start_server
    assert_success
    assert_eq "-game left4dead2 -console -nomaster -maxplayers 8 +ip 0.0.0.0 +hostport 27100 +tv_port 27200 +map c1m1_hotel" \
        "$(cat "$TEST_LOG/srcds_run.log")" "srcds_run arguments"
}

test_start_launch_has_no_versus_or_dead_flags() {
    fake_installed_server
    export RCON_PASSWORD=secret
    start_server
    assert_success
    local args
    args="$(cat "$TEST_LOG/srcds_run.log")"
    local bad
    for bad in versus +port update_script -steam_dir +exec; do
        [[ "$args" != *"$bad"* ]] || fail "launch arguments contain '$bad': $args"
    done
}

test_start_runs_from_server_dir() {
    fake_installed_server
    export RCON_PASSWORD=secret
    start_server
    assert_success
    assert_eq "$(cd "$L4D2_HOME" && pwd)" "$(cat "$TEST_LOG/srcds_run_cwd.log")"
}

test_start_renders_server_env_cfg() {
    fake_installed_server
    export RCON_PASSWORD=s3cret SERVER_NAME="My Coop Server" SURVIVOR_LIMIT=7
    start_server
    assert_success
    local cfg="$GAME_DIR/cfg/server_env.cfg"
    assert_file_contains "$cfg" 'hostname "My Coop Server"'
    assert_file_contains "$cfg" 'rcon_password "s3cret"'
    assert_file_contains "$cfg" 'l4d_maxplayers "7"'
    assert_file_contains "$cfg" 'sv_maxplayers 7'
    assert_file_contains "$cfg" 'sm_cvar l4d_maxplayers "7"'
    assert_file_contains "$cfg" 'sm_cvar l4d_survivor_limit "7"'
    assert_file_contains "$cfg" 'sm_cvar sv_maxplayers 7'
    assert_file_contains "$cfg" 'sm_cvar sv_setmax 7'
}

test_start_rerender_replaces_old_values() {
    fake_installed_server
    export RCON_PASSWORD=first SURVIVOR_LIMIT=5
    start_server
    assert_success
    RCON_PASSWORD=second SURVIVOR_LIMIT=8 start_server
    assert_success
    local cfg="$GAME_DIR/cfg/server_env.cfg"
    assert_file_contains "$cfg" 'rcon_password "second"'
    assert_file_not_contains "$cfg" 'first'
    assert_file_contains "$cfg" 'sm_cvar sv_setmax 8'
    assert_file_not_contains "$cfg" 'sm_cvar sv_setmax 5'
}

test_start_renders_superversus_cfg() {
    fake_installed_server
    export RCON_PASSWORD=secret SURVIVOR_LIMIT=8
    start_server
    assert_success
    local cfg="$GAME_DIR/cfg/sourcemod/l4d_superversus.cfg"
    assert_file_exists "$cfg"
    [[ ! -L "$cfg" ]] || fail "l4d_superversus.cfg must be a rendered file, not a symlink"
    assert_file_contains "$cfg" 'l4d_survivor_limit "8"'
    assert_eq "1" "$(grep -c '^l4d_survivor_limit ' "$cfg")" "number of l4d_survivor_limit lines"
    # Other plugin settings are copied unchanged from the template.
    assert_file_contains "$cfg" 'l4d_infected_limit "5"'
    assert_file_contains "$cfg" 'l4d_XtraHP "1"'
    # The repo template itself is not modified.
    assert_file_contains "$REPO/scripts/l4d_superversus.cfg" 'l4d_survivor_limit "5"'
}

test_start_syncs_workshop_addons() {
    fake_installed_server
    export RCON_PASSWORD=secret
    stub_repo_script download_plugin.sh
    echo "424242" > "$REPO/scripts/workshop_addons.txt"
    start_server
    assert_success
    assert_called download_plugin.sh "424242"
}

test_start_workshop_failure_does_not_block_start() {
    fake_installed_server
    export RCON_PASSWORD=secret
    stub_repo_script download_plugin.sh 1
    echo "424242" > "$REPO/scripts/workshop_addons.txt"
    start_server
    assert_success
    assert_output_contains "WARNING: workshop addon 424242"
    assert_file_exists "$TEST_LOG/srcds_run.log"
}

test_start_runs_directly_as_steam_user() {
    fake_installed_server
    export RCON_PASSWORD=secret
    start_server
    assert_success
    assert_not_called runuser
}

test_start_uses_runuser_when_root() {
    require_other_steam_user
    fake_installed_server
    export RCON_PASSWORD=secret
    start_server
    assert_success
    assert_called runuser "-u steamcmd -- env HOME=$(getent passwd steamcmd | cut -d: -f6) ./srcds_run -game left4dead2"
}

# ---------------------------------------------------------------- server.cfg

# Non-comment lines of server.cfg with CR and trailing comments stripped.
cfg_lines() {
    tr -d '\r' < "$REPO/scripts/server.cfg" | sed -e 's#//.*##' -e 's/[[:space:]]*$//' | grep -v '^[[:space:]]*$'
}

test_server_cfg_execs_server_env_last() {
    assert_eq "exec server_env.cfg" "$(cfg_lines | tail -n 1)" "last command in server.cfg"
}

test_server_cfg_has_no_env_managed_settings() {
    local managed
    managed="$(cfg_lines | awk '{print ($1 == "sm_cvar") ? $2 : $1}' \
        | grep -xE 'hostname|rcon_password|l4d_maxplayers|sv_maxplayers|l4d_survivor_limit|sv_setmax' || true)"
    [[ -z "$managed" ]] || fail "server.cfg sets values that come from .env: $managed"
}

test_server_cfg_has_no_duplicate_cvars() {
    local dupes
    dupes="$(cfg_lines | awk '{print ($1 == "sm_cvar") ? $2 : $1}' \
        | grep -vxE 'exec|writeip|writeid' | sort | uniq -d)"
    [[ -z "$dupes" ]] || fail "duplicate settings in server.cfg: $dupes"
}

test_server_cfg_rate_not_below_minrate() {
    local rate minrate
    rate="$(cfg_lines | awk '$1 == "rate" {print $2}')"
    minrate="$(cfg_lines | awk '$1 == "sv_minrate" {print $2}')"
    (( rate >= minrate )) || fail "rate ($rate) is below sv_minrate ($minrate)"
}

test_server_cfg_is_coop() {
    assert_eq "sm_cvar mp_gamemode coop" "$(cfg_lines | grep 'mp_gamemode')"
}
