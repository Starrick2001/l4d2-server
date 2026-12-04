#!/bin/bash
# Static checks on the repo files themselves (not the sandbox copy).
# Files that are not present inside the container (compose file, .env.example)
# are skipped there.

repo_scripts() {
    printf '%s\n' "$SOURCE_REPO"/scripts/*.sh "$SOURCE_REPO"/tests/*.sh "$SOURCE_REPO"/tests/stubs/*
}

test_static_scripts_parse() {
    local f
    while IFS= read -r f; do
        bash -n "$f" 2>/dev/null || fail "syntax error in $f: $(bash -n "$f" 2>&1)"
    done < <(repo_scripts)
}

test_static_scripts_use_lf_line_endings() {
    local f crlf=()
    while IFS= read -r f; do
        grep -q $'\r' "$f" && crlf+=("$f")
    done < <(repo_scripts)
    [[ ${#crlf[@]} -eq 0 ]] || fail "CRLF line endings (bash cannot run these in Linux): ${crlf[*]}"
}

test_static_scripts_have_bash_shebang() {
    local f
    while IFS= read -r f; do
        assert_eq "#!/bin/bash" "$(head -n 1 "$f")" "shebang of $f"
    done < <(repo_scripts)
}

test_static_scripts_are_strict() {
    local f
    for f in install_l4d2_server.sh start_l4d2_server.sh download_plugin.sh docker-entrypoint.sh; do
        assert_file_contains "$SOURCE_REPO/scripts/$f" "set -euo pipefail"
    done
}

test_static_bundled_superversus_present() {
    [[ -s "$SOURCE_REPO/bundles/l4d_superversus.smx" ]] || fail "bundles/l4d_superversus.smx missing or empty"
}

test_static_superversus_template_has_survivor_limit() {
    assert_eq "1" "$(grep -c '^l4d_survivor_limit ' "$SOURCE_REPO/scripts/l4d_superversus.cfg")" \
        "l4d_survivor_limit lines in template"
}

test_static_admin_file_present() {
    [[ -s "$SOURCE_REPO/admin_simple.ini" ]] || fail "admin_simple.ini missing or empty"
}

test_static_env_example_matches_defaults() {
    [[ -f "$SOURCE_REPO/.env.example" ]] || skip ".env.example not present (inside container)"
    run bash -c "set -a; . '$SOURCE_REPO/.env.example'; set +a; . '$REPO/scripts/common.sh' && echo \"\$SERVER_NAME|\$SERVER_PORT|\$TV_PORT|\$MAP|\$SURVIVOR_LIMIT|\$TZ\""
    assert_success
    assert_eq "L4D2 Server|27016|27020|c2m1_highway|5|Asia/Ho_Chi_Minh" "$output"
}

test_static_compose_ports_follow_env() {
    local compose="$SOURCE_REPO/docker-compose.yml"
    [[ -f "$compose" ]] || skip "docker-compose.yml not present (inside container)"
    local proto
    for proto in tcp udp; do
        assert_file_contains "$compose" "\${SERVER_PORT:-27016}:\${SERVER_PORT:-27016}/$proto"
        assert_file_contains "$compose" "\${TV_PORT:-27020}:\${TV_PORT:-27020}/$proto"
    done
    assert_file_contains "$compose" "l4d2_data:/opt/steamcmd"
}

test_static_dockerfile_has_no_missing_copy() {
    local dockerfile="$SOURCE_REPO/Dockerfile"
    [[ -f "$dockerfile" ]] || skip "Dockerfile not present (inside container)"
    local src
    while read -r src; do
        assert_file_exists "$SOURCE_REPO/$src"
    done < <(awk 'toupper($1) == "COPY" {print $2}' "$dockerfile")
}
