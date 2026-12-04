#!/bin/bash
# Tests for scripts/docker-entrypoint.sh.

setup_entrypoint() {
    stub_repo_script install_l4d2_server.sh
    stub_repo_script start_l4d2_server.sh
}

entrypoint() { run bash "$REPO/scripts/docker-entrypoint.sh"; }

test_entrypoint_installs_on_first_start() {
    setup_entrypoint
    entrypoint
    assert_success
    assert_output_contains "First start"
    assert_eq "--game-only" "$(cat "$(stub_log install_l4d2_server.sh)")"
    assert_eq "1" "$(call_count start_l4d2_server.sh)"
}

test_entrypoint_skips_install_when_marker_exists() {
    setup_entrypoint
    mkdir -p "$L4D2_HOME"
    touch "$L4D2_HOME/.install-complete"
    entrypoint
    assert_success
    assert_not_called install_l4d2_server.sh
    assert_eq "1" "$(call_count start_l4d2_server.sh)"
}

test_entrypoint_does_not_start_when_install_fails() {
    stub_repo_script install_l4d2_server.sh 3
    stub_repo_script start_l4d2_server.sh
    entrypoint
    assert_status 3
    assert_not_called start_l4d2_server.sh
}

test_entrypoint_propagates_start_exit_code() {
    stub_repo_script install_l4d2_server.sh
    stub_repo_script start_l4d2_server.sh 7
    mkdir -p "$L4D2_HOME"
    touch "$L4D2_HOME/.install-complete"
    entrypoint
    assert_status 7
}

test_entrypoint_rejects_invalid_env() {
    setup_entrypoint
    SURVIVOR_LIMIT=20 entrypoint
    assert_failure
    assert_output_contains "SURVIVOR_LIMIT must be between 5 and 8"
    assert_not_called install_l4d2_server.sh
    assert_not_called start_l4d2_server.sh
}
