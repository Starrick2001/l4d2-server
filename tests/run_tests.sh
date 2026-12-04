#!/bin/bash
# Offline test suite for the L4D2 server scripts.
#
# Usage: tests/run_tests.sh [name-filter]
#   name-filter  only run tests whose name contains this text
#   KEEP_SANDBOX=1  keep each test's temp dir for debugging
#   VERBOSE=1       print output of passing tests too
#
# In Docker (no game download, does not touch the l4d2_data volume contents):
#   docker compose run --rm --entrypoint /work/tests/run_tests.sh l4d2_server

set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tests/lib.sh
. "$TESTS_DIR/lib.sh"

filter="${1:-}"
passed=0
failed=0
skipped=0
failures=()
result_file="$(mktemp)"

for file in "$TESTS_DIR"/test_*.sh; do
    names="$( (. "$file"; declare -F) | awk '$3 ~ /^test_/ {print $3}')"
    [[ -z "$names" ]] && continue
    echo "== $(basename "$file")"
    while IFS= read -r name; do
        [[ -n "$filter" && "$name" != *"$filter"* ]] && continue
        (
            # shellcheck source=tests/lib.sh
            . "$TESTS_DIR/lib.sh"
            # shellcheck disable=SC1090
            . "$file"
            setup_sandbox
            trap teardown_sandbox EXIT
            set -e
            "$name"
        ) > "$result_file" 2>&1
        rc=$?
        if [[ $rc -eq 0 ]]; then
            passed=$((passed + 1))
            echo "  ok    $name"
            [[ -n "${VERBOSE:-}" ]] && cat "$result_file"
        elif [[ $rc -eq $SKIP_STATUS ]]; then
            skipped=$((skipped + 1))
            echo "  skip  $name ($(grep -m1 'SKIP:' "$result_file" | sed 's/.*SKIP: //'))"
        else
            failed=$((failed + 1))
            failures+=("$name")
            echo "  FAIL  $name"
            sed 's/^/        /' "$result_file"
        fi
    done <<< "$names"
done

rm -f "$result_file"

echo ""
echo "passed: $passed  failed: $failed  skipped: $skipped"
if (( failed > 0 )); then
    printf '  failed: %s\n' "${failures[@]}"
    exit 1
fi
