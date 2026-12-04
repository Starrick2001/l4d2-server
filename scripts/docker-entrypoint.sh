#!/bin/bash
# Docker entrypoint: install the game into the volume on first start, then run it.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
. "$SCRIPT_DIR/common.sh"

if [[ ! -f "$INSTALL_MARKER" ]]; then
    echo "[*] First start: installing L4D2 into $L4D2_HOME (about 12 GB)..."
    "$SCRIPT_DIR/install_l4d2_server.sh" --game-only
fi

exec "$SCRIPT_DIR/start_l4d2_server.sh"
