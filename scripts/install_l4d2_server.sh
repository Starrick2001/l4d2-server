#!/bin/bash
# Install a Left 4 Dead 2 dedicated server with Metamod:Source, SourceMod,
# L4DToolZ and SuperVersus.
#
# Usage: install_l4d2_server.sh [--deps-only | --game-only]
#   (no flag)    full install for a bare-metal host
#   --deps-only  system packages + steam user only (used by `docker build`)
#   --game-only  game files, mods, configs, workshop addons (used by the Docker entrypoint)
#
# Safe to re-run: finished steps are skipped.

set -euo pipefail

# shellcheck source=scripts/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

METAMOD_VERSION="1.12.0-git1225"
METAMOD_URL="https://github.com/alliedmodders/metamod-source/releases/download/1.12.0.1225/mmsource-${METAMOD_VERSION}-linux.tar.gz"
METAMOD_DROP="https://mms.alliedmods.net/mmsdrop/1.12"

SOURCEMOD_VERSION="1.12.0-git7250"
SOURCEMOD_URL="https://github.com/alliedmodders/sourcemod/releases/download/1.12.0.7250/sourcemod-${SOURCEMOD_VERSION}-linux.tar.gz"
SOURCEMOD_DROP="https://sm.alliedmods.net/smdrop/1.12"

L4DTOOLZ_VERSION="2.2.0"
L4DTOOLZ_URL="https://github.com/Accelerator74/l4dtoolz/releases/download/${L4DTOOLZ_VERSION}/l4dtoolz-l4d2-linux-ef2a8df.tar.gz"

# SuperVersus 1.5.4 from the original AlliedModders post
# https://forums.alliedmods.net/showthread.php?p=830069
SUPERVERSUS_VERSION="1.5.4"
SUPERVERSUS_SOURCE_URL="https://forums.alliedmods.net/attachment.php?attachmentid=54755"

VERSIONS_DIR="$L4D2_HOME/.versions"

# ---------------------------------------------------------------------------

installed_version_is() { # <component> <version>
    [[ -f "$VERSIONS_DIR/$1" && "$(cat "$VERSIONS_DIR/$1")" == "$2" ]]
}

mark_installed() { # <component> <version>
    mkdir -p "$VERSIONS_DIR"
    echo "$2" > "$VERSIONS_DIR/$1"
}

# Download <url> to <file>; on failure resolve the newest build from an
# AlliedModders drop (whose *-latest-linux file holds the tarball name).
download_with_drop_fallback() { # <url> <drop-base-url> <latest-file> <out>
    local url="$1" drop="$2" latest="$3" out="$4" name
    if wget -O "$out" "$url"; then
        return 0
    fi
    echo "WARNING: download failed: $url; trying $drop/$latest" >&2
    name="$(wget -qO- "$drop/$latest" | tr -d '[:space:]')" || name=""
    [[ -n "$name" ]] || die "could not resolve latest build from $drop/$latest"
    wget -O "$out" "$drop/$name"
}

# ---------------------------------------------------------------------------

install_deps() {
    echo "[*] Setting timezone to $TZ..."
    export DEBIAN_FRONTEND=noninteractive
    ln -fs "/usr/share/zoneinfo/$TZ" /etc/localtime
    echo "$TZ" > /etc/timezone

    echo "[*] Installing system packages..."
    apt-get update
    apt-get install -y software-properties-common
    add-apt-repository -y multiverse
    dpkg --add-architecture i386
    apt-get update

    echo steam steam/question select "I AGREE" | debconf-set-selections
    echo steam steam/license note '' | debconf-set-selections

    apt-get install -y \
        locales \
        lib32gcc-s1 \
        lib32stdc++6 \
        libc6:i386 \
        libstdc++6:i386 \
        gcc-multilib \
        curl \
        wget \
        jq \
        ca-certificates \
        vim \
        unzip \
        steamcmd

    echo "[*] Installing en_US.UTF-8 locale..."
    locale-gen en_US.UTF-8
    update-locale LANG=en_US.UTF-8

    echo "[*] Creating steam user..."
    if ! id "$STEAM_USER" &>/dev/null; then
        useradd -m -s /bin/bash "$STEAM_USER"
    fi
    mkdir -p "$STEAM_HOME"
    chown "$STEAM_USER:$STEAM_USER" "$STEAM_HOME"
}

install_game() {
    echo "[*] Installing/updating L4D2 dedicated server..."
    mkdir -p "$L4D2_HOME"
    chown "$STEAM_USER:$STEAM_USER" "$STEAM_HOME" "$L4D2_HOME"
    # The Linux-only download fails for anonymous logins, so fetch the
    # Windows depot first and then the Linux one over it.
    local platform
    for platform in windows linux; do
        as_steam "$STEAMCMD" \
            +@sSteamCmdForcePlatformType "$platform" \
            +force_install_dir "$L4D2_HOME" \
            +login anonymous \
            +app_update 222860 validate \
            +quit
    done
}

install_metamod() {
    if installed_version_is metamod "$METAMOD_VERSION"; then
        echo "[*] Metamod:Source $METAMOD_VERSION already installed"
        return
    fi
    echo "[*] Installing Metamod:Source $METAMOD_VERSION..."
    local archive
    archive="$(mktemp)"
    download_with_drop_fallback "$METAMOD_URL" "$METAMOD_DROP" mmsource-latest-linux "$archive"
    tar -xzf "$archive" -C "$GAME_DIR"
    rm -f "$archive"
    mark_installed metamod "$METAMOD_VERSION"
}

install_sourcemod() {
    if installed_version_is sourcemod "$SOURCEMOD_VERSION"; then
        echo "[*] SourceMod $SOURCEMOD_VERSION already installed"
        return
    fi
    echo "[*] Installing SourceMod $SOURCEMOD_VERSION..."
    local archive
    archive="$(mktemp)"
    download_with_drop_fallback "$SOURCEMOD_URL" "$SOURCEMOD_DROP" sourcemod-latest-linux "$archive"
    tar -xzf "$archive" -C "$GAME_DIR"
    rm -f "$archive"
    mark_installed sourcemod "$SOURCEMOD_VERSION"
}

install_l4dtoolz() {
    if installed_version_is l4dtoolz "$L4DTOOLZ_VERSION"; then
        echo "[*] L4DToolZ $L4DTOOLZ_VERSION already installed"
        return
    fi
    echo "[*] Installing L4DToolZ $L4DTOOLZ_VERSION..."
    local archive
    archive="$(mktemp)"
    wget -O "$archive" "$L4DTOOLZ_URL"
    tar -xzf "$archive" -C "$GAME_DIR"
    rm -f "$archive"
    [[ -f "$GAME_DIR/addons/metamod/l4dtoolz.vdf" ]] || die "L4DToolZ install failed: l4dtoolz.vdf not found"
    mark_installed l4dtoolz "$L4DTOOLZ_VERSION"
}

install_superversus() {
    if installed_version_is superversus "$SUPERVERSUS_VERSION"; then
        echo "[*] SuperVersus $SUPERVERSUS_VERSION already installed"
        return
    fi
    echo "[*] Installing SuperVersus $SUPERVERSUS_VERSION..."
    local scripting="$GAME_DIR/addons/sourcemod/scripting"
    local plugins="$GAME_DIR/addons/sourcemod/plugins"
    local tmp spcomp
    tmp="$(mktemp -d)"
    mkdir -p "$plugins"

    # Compile the official source with the installed SourceMod compiler;
    # fall back to the bundled plugin if the download or compile fails.
    spcomp="$scripting/spcomp"
    [[ -f "$scripting/spcomp64" ]] && spcomp="$scripting/spcomp64"
    if wget -O "$tmp/l4d_superversus.sp" "$SUPERVERSUS_SOURCE_URL" \
        && chmod +x "$spcomp" \
        && "$spcomp" "$tmp/l4d_superversus.sp" -i "$scripting/include" -o "$tmp/l4d_superversus.smx" \
        && [[ -s "$tmp/l4d_superversus.smx" ]]; then
        install -m 644 "$tmp/l4d_superversus.sp" "$scripting/l4d_superversus.sp"
        install -m 644 "$tmp/l4d_superversus.smx" "$plugins/l4d_superversus.smx"
    else
        echo "WARNING: SuperVersus download/compile failed; using bundled l4d_superversus.smx" >&2
        local fallback="$REPO_DIR/bundles/l4d_superversus.smx"
        [[ -s "$fallback" ]] || die "bundled SuperVersus plugin is missing or empty: $fallback"
        install -m 644 "$fallback" "$plugins/l4d_superversus.smx"
    fi
    rm -rf "$tmp"
    mark_installed superversus "$SUPERVERSUS_VERSION"
}

install_mods() {
    mkdir -p "$GAME_DIR/addons"
    install_metamod
    install_sourcemod
    install_l4dtoolz
    install_superversus
}

install_configs() {
    echo "[*] Installing SourceMod admin configuration..."
    local admin_source="$REPO_DIR/admin_simple.ini"
    [[ -f "$admin_source" ]] || die "SourceMod admin configuration not found: $admin_source"
    mkdir -p "$GAME_DIR/addons/sourcemod/configs"
    install -m 640 "$admin_source" "$GAME_DIR/addons/sourcemod/configs/admins_simple.ini"

    echo "[*] Linking server configuration..."
    mkdir -p "$GAME_DIR/cfg/sourcemod"
    ln -sf "$SCRIPT_DIR/server.cfg" "$GAME_DIR/cfg/server.cfg"
    # l4d_superversus.cfg and server_env.cfg are rendered by start_l4d2_server.sh.
}

configure_firewall() {
    if command -v ufw >/dev/null 2>&1; then
        echo "[*] Allowing ports $SERVER_PORT and $TV_PORT (TCP/UDP) through UFW..."
        ufw allow "$SERVER_PORT/tcp"
        ufw allow "$SERVER_PORT/udp"
        ufw allow "$TV_PORT/tcp"
        ufw allow "$TV_PORT/udp"
    else
        echo "[*] UFW is not installed; skipping firewall rules."
    fi
}

install_server() {
    install_game
    install_mods
    install_configs
    # Files extracted above are root-owned; the server runs as the steam user.
    chown -R "$STEAM_USER:$STEAM_USER" "$STEAM_HOME"
    echo "[*] Downloading workshop addons..."
    sync_workshop
    touch "$INSTALL_MARKER"
    chown "$STEAM_USER:$STEAM_USER" "$INSTALL_MARKER"
}

# ---------------------------------------------------------------------------

[[ "$(id -u)" -eq 0 ]] || die "run as root (sudo $0)"

case "${1:-}" in
    --deps-only)
        install_deps
        ;;
    --game-only)
        install_server
        ;;
    "")
        install_deps
        install_server
        configure_firewall
        ;;
    *)
        die "unknown option '$1' (expected --deps-only, --game-only or nothing)"
        ;;
esac

echo "[*] Done."
if [[ "${1:-}" != "--deps-only" ]]; then
    echo ""
    echo "Server directory: $L4D2_HOME"
    echo "Configure $REPO_DIR/.env (see .env.example), then run:"
    echo "  sudo $SCRIPT_DIR/start_l4d2_server.sh"
fi
