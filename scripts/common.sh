#!/bin/bash
# Shared configuration for the L4D2 server scripts.
# Source this file; do not execute it directly.
# Values come from <repo>/.env (if present), then the environment, then the defaults below.

COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_DIR="$COMMON_DIR"
REPO_DIR="$(cd "$COMMON_DIR/.." && pwd)"

if [[ -f "$REPO_DIR/.env" ]]; then
    set -a
    # shellcheck disable=SC1091
    . "$REPO_DIR/.env"
    set +a
fi

STEAM_USER="${STEAM_USER:-steamcmd}"
STEAMCMD="${STEAMCMD:-/usr/games/steamcmd}"
STEAM_HOME="${STEAM_HOME:-/opt/steamcmd}"
L4D2_HOME="${L4D2_HOME:-$STEAM_HOME/l4d2_server}"
GAME_DIR="$L4D2_HOME/left4dead2"
WORKSHOP_DIR="$GAME_DIR/addons/workshop"
WORKSHOP_LIST="$SCRIPT_DIR/workshop_addons.txt"
INSTALL_MARKER="$L4D2_HOME/.install-complete"

SERVER_NAME="${SERVER_NAME:-L4D2 Server}"
RCON_PASSWORD="${RCON_PASSWORD:-}"
SERVER_PORT="${SERVER_PORT:-27016}"
TV_PORT="${TV_PORT:-27020}"
MAP="${MAP:-c2m1_highway}"
SURVIVOR_LIMIT="${SURVIVOR_LIMIT:-5}"
TZ="${TZ:-Asia/Ho_Chi_Minh}"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

for _var in SERVER_PORT TV_PORT SURVIVOR_LIMIT; do
    [[ "${!_var}" =~ ^[0-9]+$ ]] || die "$_var must be a number (got '${!_var}')"
done
unset _var
(( SURVIVOR_LIMIT >= 5 && SURVIVOR_LIMIT <= 8 )) || die "SURVIVOR_LIMIT must be between 5 and 8 (got $SURVIVOR_LIMIT)"

# Run a command as $STEAM_USER (directly if we already are that user).
as_steam() {
    if [[ "$(id -un)" == "$STEAM_USER" ]]; then
        "$@"
    else
        local steam_user_home
        steam_user_home="$(getent passwd "$STEAM_USER" | cut -d: -f6)"
        runuser -u "$STEAM_USER" -- env HOME="$steam_user_home" "$@"
    fi
}

# Download every workshop addon listed in $WORKSHOP_LIST. Failures only warn.
sync_workshop() {
    [[ -f "$WORKSHOP_LIST" ]] || return 0
    local line id
    while IFS= read -r line || [[ -n "$line" ]]; do
        id="${line%%#*}"
        id="${id//[[:space:]]/}"
        [[ -z "$id" ]] && continue
        if ! "$SCRIPT_DIR/download_plugin.sh" "$id"; then
            echo "WARNING: workshop addon $id could not be downloaded" >&2
        fi
    done < "$WORKSHOP_LIST"
}
