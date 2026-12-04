#!/bin/bash
# Tests for scripts/download_plugin.sh (Steam Workshop .vpk downloader).

download() { run bash "$REPO/scripts/download_plugin.sh" "$@"; }

api_response_with_url() {
    printf '{"response":{"publishedfiledetails":[{"publishedfileid":"%s","file_url":"%s"}]}}' "$1" "$2"
}

test_download_usage_errors() {
    download
    assert_status 1
    assert_output_contains "Usage:"

    download abc
    assert_status 1
    assert_output_contains "Usage:"

    download 123 456
    assert_status 1
    assert_output_contains "Usage:"
}

test_download_skips_existing_file() {
    mkdir -p "$GAME_DIR/addons/workshop"
    echo "existing" > "$GAME_DIR/addons/workshop/123.vpk"
    download 123
    assert_success
    assert_output_contains "already downloaded"
    assert_not_called curl
    assert_eq "existing" "$(cat "$GAME_DIR/addons/workshop/123.vpk")"
}

test_download_fetches_addon() {
    require_cmd jq
    export CURL_RESPONSE
    CURL_RESPONSE="$(api_response_with_url 123 "https://cdn.example.test/ugc/abc")"
    download 123
    assert_success
    assert_eq "VPKDATA" "$(cat "$GAME_DIR/addons/workshop/123.vpk")"
    assert_file_missing "$GAME_DIR/addons/workshop/.123.vpk.part"
    assert_called curl "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/"
    assert_called curl "publishedfileids[0]=123"
    assert_called curl "https://cdn.example.test/ugc/abc"
}

test_download_creates_workshop_dir() {
    require_cmd jq
    export CURL_RESPONSE
    CURL_RESPONSE="$(api_response_with_url 5 "https://cdn.example.test/x")"
    assert_file_missing "$GAME_DIR/addons/workshop"
    download 5
    assert_success
    assert_file_exists "$GAME_DIR/addons/workshop/5.vpk"
}

test_download_fails_without_file_url() {
    require_cmd jq
    export CURL_RESPONSE='{"response":{"publishedfiledetails":[{"publishedfileid":"123","result":9}]}}'
    download 123
    assert_status 1
    assert_output_contains "did not provide a direct download URL"
    assert_file_missing "$GAME_DIR/addons/workshop/123.vpk"
}

test_download_failure_leaves_no_partial_file() {
    require_cmd jq
    export CURL_RESPONSE
    CURL_RESPONSE="$(api_response_with_url 123 "https://cdn.example.test/x")"
    export CURL_FAIL=1
    download 123
    assert_status 1
    assert_file_missing "$GAME_DIR/addons/workshop/123.vpk"
    assert_file_missing "$GAME_DIR/addons/workshop/.123.vpk.part"
}

test_download_writes_as_steam_user() {
    require_cmd jq
    require_other_steam_user
    export CURL_RESPONSE
    CURL_RESPONSE="$(api_response_with_url 123 "https://cdn.example.test/x")"
    download 123
    assert_success
    assert_called runuser "-u steamcmd -- env HOME=$(getent passwd steamcmd | cut -d: -f6) curl -fL https://cdn.example.test/x"
    assert_called runuser "mv -f"
}
