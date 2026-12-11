#!/usr/bin/env bash
# Install or refresh the drive monitor:
#   sudo bash install.sh
# Run it from the folder you want the monitor to live in. Any folder works if its
# disk is NOT part of the arrays being monitored (on ZimaOS, /DATA/drive-monitor is
# safe; /DATA/AppData can live on the RAID array). It warns if the folder is on an
# md array. Re-run after replacing, adding or removing a drive or array.
#
# Settings live in .env (created on first run): NTFY_TOPIC, NTFY_URL, NTFY_TOKEN,
# HEALTHCHECK_URL, DAILY_ALIVE, TZ, SCRUTINY_PORT, MD, DISKS, TEMP_MAX, HOST_NAME.
# RENDER_ONLY=1 writes the config files and the final compose file, then stops.
# BUILD_LOCAL=1 always builds md-watch here instead of pulling the published image.
set -euo pipefail
cd "$(dirname "$0")"
DIR="$PWD"

# Warn when this folder is stored on an md RAID array (directly, or through LVM,
# LUKS etc. on top of one): the monitor would go down with the array it watches.
# cd above already followed any link (ZimaOS's /DATA/AppData can point onto the array).
on_array=""
src=$(df -P "$DIR" 2>/dev/null | awk 'NR==2 {print $1}') || src=""
case "$src" in /dev/*)
  dev=$(readlink -f "$src" 2>/dev/null || echo "$src")
  case "${dev##*/}" in md*) on_array="${dev##*/}" ;; esac
  if [ -z "$on_array" ] && command -v lsblk >/dev/null 2>&1; then
    # -s lists the device and everything under it; md arrays have TYPE raid0/1/4/5/6/10 or linear
    on_array=$(lsblk -nrso NAME,TYPE "$src" 2>/dev/null | awk '$2 ~ /^(raid|linear)/ {print $1; exit}')
  fi ;;
esac
array_warning() {
  [ -n "$on_array" ] || return 0
  echo "WARNING: $DIR is stored on the RAID array $on_array ($src)."
  echo "         If that array fails, the monitor goes down with it and can't warn you."
  echo "         Move this folder to a disk outside the arrays (e.g. /DATA/drive-monitor on ZimaOS)"
  echo "         and run install.sh from there."
}
array_warning

if [ ! -f .env ]; then
  topic="drive-alerts-$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's|.*/zoneinfo/||p' || true); tz="${tz:-UTC}"
  cat > .env <<ENV
# ntfy: the topic name is the password for your alerts; keep it private.
NTFY_TOPIC=$topic
NTFY_URL=https://ntfy.sh
# Access token, if your ntfy server requires one (self-hosted with auth, or ntfy Pro).
NTFY_TOKEN=
# Optional dead-man switch: a Healthchecks.io ping URL (https://hc-ping.com/<uuid>).
# md-watch pings it every 5 min; if the pings stop, Healthchecks alerts you.
HEALTHCHECK_URL=
# Quiet daily "alive" push (Tue-Sun): yes or no. "no" still warns if an array isn't clean.
DAILY_ALIVE=yes
TZ=$tz
SCRUTINY_PORT=8090
# md arrays to watch: auto, or a list such as "md0 md1"
MD=auto
# disks to watch: auto, or a list such as "sda:auto sdb:sat"
DISKS=auto
TEMP_MAX=55
ENV
  chmod 600 .env
  echo "Created .env with a new private ntfy topic."
fi
# Read .env the way Docker does (KEY=value per line, no shell evaluation), so
# MD=md0 md1 works with or without quotes.
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in ''|'#'*) continue ;; esac
  k="${line%%=*}"; v="${line#*=}"
  case "$k" in *[!A-Za-z0-9_]*|'') continue ;; esac
  case "$v" in \"*\") v="${v#\"}"; v="${v%\"}" ;; \'*\') v="${v#\'}"; v="${v%\'}" ;; esac
  export "$k=$v"
done < .env
NTFY_URL="${NTFY_URL:-https://ntfy.sh}"; SCRUTINY_PORT="${SCRUTINY_PORT:-8090}"
HOST_NAME="${HOST_NAME:-$(hostname)}"

mkdir -p scrutiny/config scrutiny/influxdb md-watch/state
# forget drives/arrays remembered from before (so removed ones stop alerting)
rm -f md-watch/state/disks.seen md-watch/state/arrays.seen

# Scrutiny: same ntfy server/token as md-watch. Readable by root only (holds the topic).
scheme="${NTFY_URL%%://*}"; host="${NTFY_URL#*://}"; host="${host%/}"
umask 077
cat > scrutiny/config/scrutiny.yaml <<YAML
version: 1
notify:
  urls:
    - "ntfy://${NTFY_TOKEN:+:$NTFY_TOKEN@}$host/${NTFY_TOPIC}?priority=high&tags=floppy_disk&scheme=$scheme"
YAML
umask 022
chmod 600 scrutiny/config/scrutiny.yaml   # also fixes files from older installs
# USB disks need smartctl type "sat"
{
  echo "version: 1"
  echo "devices:"
  for p in /sys/block/sd*; do
    [ -e "$p" ] || continue
    case "$(readlink "$p")" in */usb*) printf '  - device: /dev/%s\n    type: sat\n' "${p##*/}" ;; esac
  done
} > scrutiny/config/collector.yaml
echo "Scrutiny will read these USB disks with -d sat:"; grep device: scrutiny/config/collector.yaml || echo "  (none found)"

# Final compose file: absolute paths and settings filled in, so it works from anywhere.
# On ZimaOS/CasaOS it goes in the app folder, which makes it a dashboard tile.
if [ -d /var/lib/casaos/apps ]; then OUT=/var/lib/casaos/apps/drive-monitor/docker-compose.yml
else OUT="$DIR/docker-compose.local.yml"; fi
mkdir -p "$(dirname "$OUT")"
render() {
  local args=(-e "s#\\./#$DIR/#g" -e "s#env_file: \\.env#env_file: $DIR/.env#") v
  # ${VAR:-default}: the .env value if set, else the default written in the compose file
  for v in TZ HOST_NAME SCRUTINY_PORT MD DISKS TEMP_MAX; do
    if [ -n "${!v:-}" ]; then args+=(-e "s#\\\${$v:-[^}]*}#${!v}#g")
    else args+=(-e "s#\\\${$v:-\\([^}]*\\)}#\\1#g"); fi
  done
  sed "${args[@]}" docker-compose.yml
}
render > "$OUT"
echo "Compose file: $OUT"
[ "${RENDER_ONLY:-0}" = 1 ] && exit 0

# ZimaOS: root's home is on the read-only system disk; give docker a writable config dir.
if ! mkdir -p "${DOCKER_CONFIG:-$HOME/.docker}" 2>/dev/null; then export DOCKER_CONFIG=/DATA/.docker; mkdir -p "$DOCKER_CONFIG"; fi
if docker compose version >/dev/null 2>&1; then DC="docker compose"; else DC="docker-compose"; fi
DCF=($DC -f "$OUT" --env-file "$DIR/.env")

if [ "${BUILD_LOCAL:-0}" != 1 ] && "${DCF[@]}" pull -q md-watch 2>/dev/null; then
  echo "Using the published md-watch image."; build=()
else
  echo "Building md-watch locally."; build=(--build)
fi
"${DCF[@]}" up -d "${build[@]}" --remove-orphans

# Scrutiny: judge only critical SMART attributes (vendor-encoded ones cause false
# alarms) and don't repeat the same alert every collection — md-watch's
# check_sectors.sh alerts whenever a bad-sector count actually goes up.
api="http://localhost:$SCRUTINY_PORT/api"
for i in $(seq 30); do curl -sf "$api/health" >/dev/null && break; sleep 2; done
if cur=$(curl -sf "$api/settings") \
  && new=$(printf '%s' "$cur" | sed -E 's/^\{"settings"://; s/,"success":true\}$//; s/"status_filter_attributes":[0-9]+/"status_filter_attributes":1/; s/"repeat_notifications":(true|false)/"repeat_notifications":false/') \
  && curl -sf -X POST -H 'Content-Type: application/json' -d "$new" "$api/settings" >/dev/null
then echo "Scrutiny: critical attributes only, no repeated alerts."
else echo "WARNING: could not apply Scrutiny settings; set them in the dashboard (Settings)."; fi

sleep 3
docker exec md-watch bash -c '. /app/lib/notify.sh; notify default "Drive monitor installed" "$(hostname): md-watch and Scrutiny are running. Expect a quiet \"alive\" ping daily at 09:00 UTC and a full check on Mondays." white_check_mark' \
  && echo "Test notification sent." || echo "WARNING: test notification failed — check internet access and the NTFY_* settings in .env."
echo
echo "Subscribe in the ntfy app to:  ${NTFY_URL%/}/${NTFY_TOPIC}"
ip=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')
echo "Scrutiny dashboard:            http://${ip:-<server-ip>}:$SCRUTINY_PORT"
[ -z "$on_array" ] || { echo; array_warning; }
