# L4D2 Dedicated Server

Scripts to install and run a Left 4 Dead 2 dedicated server for **coop campaigns with 5–8 survivors**, on a Linux host or in Docker.

Installed components:
- L4D2 dedicated server (app 222860, via SteamCMD)
- Metamod:Source 1.12 and SourceMod 1.12
- L4DToolZ 2.2.0 (lifts the player-slot limit)
- SuperVersus 1.5.4 (extra survivors; compiled from the AlliedModders source, falling back to `bundles/l4d_superversus.smx`)

The server is not listed on the master server (`-nomaster`). Players join by direct connect.

## Configuration (`.env`)

```bash
cp .env.example .env
```

| Variable | Default | Meaning |
|---|---|---|
| `SERVER_NAME` | `L4D2 Server` | Server name |
| `RCON_PASSWORD` | *(required)* | RCON password; the server refuses to start without it |
| `SERVER_PORT` | `27016` | Game port (TCP/UDP) |
| `TV_PORT` | `27020` | SourceTV port |
| `MAP` | `c2m1_highway` | Starting map |
| `SURVIVOR_LIMIT` | `5` | Survivors and player slots (5–8); bots fill empty slots |
| `TZ` | `Asia/Ho_Chi_Minh` | Server timezone |

`.env` is gitignored. On each start, `start_l4d2_server.sh` generates two files from these values:
- `cfg/server_env.cfg`, which holds hostname, RCON and slot limits and is exec'd at the end of `server.cfg`
- `cfg/sourcemod/l4d_superversus.cfg`, built from `scripts/l4d_superversus.cfg`

All other game settings live in [scripts/server.cfg](scripts/server.cfg).

## Option A: Linux host (Ubuntu/Debian)

Requirements: root access, 20 GB+ free disk.

```bash
sudo scripts/install_l4d2_server.sh   # deps, steamcmd user, game, mods, configs, ufw rules
sudo scripts/start_l4d2_server.sh     # runs in the foreground; Ctrl+C to stop
```

The install script can safely be re-run. Mods that are already at the pinned version are skipped, and the game files are validated and updated.

## Option B: Docker

```bash
cp .env.example .env    # set RCON_PASSWORD
docker compose up --build
```

- The image contains only system packages and scripts.
- On first start, the entrypoint installs the game (about 12 GB) into the named volume `l4d2_data` (`/opt/steamcmd`). Later starts skip the install.
- `scripts/` is bind-mounted, so config edits apply on the next container restart.
- Container and host use the same port (`SERVER_PORT`).

To update the game in Docker, remove the install marker and restart:

```bash
docker compose exec l4d2_server rm /opt/steamcmd/l4d2_server/.install-complete
docker compose restart
```

## Connecting

```
connect <server_ip>:27016
```

RCON from the game console:
```
rcon_password "<RCON_PASSWORD>"
rcon "changelevel c1m1_hotel"
```

## Workshop addons

Add Steam Workshop IDs, one per line, to [scripts/workshop_addons.txt](scripts/workshop_addons.txt). They are downloaded into `left4dead2/addons/workshop/` at install time and on every start; files that already exist are skipped. To download a single addon by hand:

```bash
sudo scripts/download_plugin.sh <workshop-id>
```

Only addons for which Steam returns a direct `file_url` can be downloaded this way. Other addons produce a warning.

## SourceMod

Paths under `/opt/steamcmd/l4d2_server/left4dead2/addons/sourcemod/`:
- `plugins/`: `.smx` plugins
- `configs/admins_simple.ini`: installed from [admin_simple.ini](admin_simple.ini). Add admins there, e.g. `"STEAM_0:0:123456" "99:z"`, then re-run the install or copy the file over.

Useful console commands: `meta list`, `sm plugins list`, `sm_reload_admins`.

## Tests

Offline tests in plain bash live in [tests/](tests/). They run the real scripts in a temp sandbox, with stubs for steamcmd, wget, curl, runuser, apt-get and ufw. Nothing is downloaded, and the installed server under `/opt/steamcmd` is not touched.

```bash
# inside Docker (recommended: all tests run there)
docker compose run --rm --entrypoint /work/tests/run_tests.sh l4d2_server

# only tests whose name contains "install"
docker compose run --rm --entrypoint /work/tests/run_tests.sh l4d2_server install
```

`KEEP_SANDBOX=1` keeps each test's temp dir, and `VERBOSE=1` prints the output of passing tests. Outside the container, tests that need root, `jq`, or permission to change system files are skipped.

| File | Covers |
|---|---|
| `test_common.sh` | defaults, `.env` loading, value validation, `as_steam`, workshop list parsing |
| `test_install.sh` | Windows-then-Linux game download, Metamod/SourceMod/L4DToolZ/SuperVersus install, version markers and re-runs, drop fallbacks, bundled SuperVersus fallback, configs/ownership, `--deps-only`, firewall |
| `test_start.sh` | launch arguments, generated `server_env.cfg` / `l4d_superversus.cfg`, RCON checks, runuser, `server.cfg` consistency |
| `test_download_plugin.sh` | Steam API call, skip existing, missing URL, partial-download cleanup |
| `test_entrypoint.sh` | first-start install, marker skip, exit codes |
| `test_static.sh` | syntax, LF line endings, shebangs, compose ports, Dockerfile COPY sources |

## Troubleshooting

- Port in use: `ss -lunp | grep 27016`
- Server logs: `/opt/steamcmd/l4d2_server/left4dead2/logs/`
- Update the game on a Linux host: `sudo scripts/install_l4d2_server.sh --game-only`
