#!/bin/bash
# Download a Steam Workshop addon (.vpk) into left4dead2/addons/workshop/.
# Usage: download_plugin.sh <workshop-addon-id>
# Exits non-zero if Steam provides no direct download URL.

set -euo pipefail

# shellcheck source=scripts/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

if [[ $# -ne 1 || ! "${1:-}" =~ ^[0-9]+$ ]]; then
  echo "Usage: $0 <workshop-addon-id>" >&2
  exit 1
fi
ADDON_ID="$1"
TARGET="$WORKSHOP_DIR/${ADDON_ID}.vpk"

if [[ -s "$TARGET" ]]; then
  echo "[*] Workshop addon $ADDON_ID already downloaded"
  exit 0
fi

as_steam mkdir -p "$WORKSHOP_DIR"

FILE_URL=$(curl -fsS -X POST \
  "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/" \
  --data-urlencode "itemcount=1" \
  --data-urlencode "publishedfileids[0]=$ADDON_ID" |
  jq -r '.response.publishedfiledetails[0].file_url // empty')

if [[ -z "$FILE_URL" ]]; then
  echo "Steam did not provide a direct download URL for addon $ADDON_ID." >&2
  exit 1
fi

echo "[*] Downloading workshop addon $ADDON_ID..."
TMP_FILE="$WORKSHOP_DIR/.${ADDON_ID}.vpk.part"
if ! as_steam curl -fL "$FILE_URL" -o "$TMP_FILE"; then
  rm -f "$TMP_FILE"
  exit 1
fi
as_steam mv -f "$TMP_FILE" "$TARGET"
