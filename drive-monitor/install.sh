#!/usr/bin/env bash
# Install/refresh the drive monitor. Run on ZimaOS from /DATA/drive-monitor
# (NOT /DATA/AppData, which on ZimaOS lives on the RAID array being monitored):
#   sudo bash install.sh
# Re-run after replacing or adding a drive.
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f .env ]; then
  topic="zima-disks-$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  tz=$(readlink /etc/localtime 2>/dev/null | sed -n 's|.*/zoneinfo/||p'); tz="${tz:-UTC}"
  printf 'NTFY_TOPIC=%s\nNTFY_URL=https://ntfy.sh\nTZ=%s\n' "$topic" "$tz" > .env
  chmod 600 .env
  echo "Created .env with a new private ntfy topic."
fi
. ./.env

# Scrutiny config: notify via ntfy; USB disks need smartctl type "sat".
mkdir -p scrutiny/config scrutiny/influxdb md-watch/state
# forget drives remembered from before (re-run this after replacing a drive)
rm -f md-watch/state/disks.seen
cat > scrutiny/config/scrutiny.yaml <<YAML
version: 1
notify:
  urls:
    - "ntfy://ntfy.sh/${NTFY_TOPIC}?priority=high&tags=floppy_disk"
YAML
{
  echo "version: 1"
  echo "devices:"
  for p in /sys/block/sd*; do
    dev="${p##*/}"
    case "$(readlink "$p")" in */usb*) printf '  - device: /dev/%s\n    type: sat\n' "$dev" ;; esac
  done
} > scrutiny/config/collector.yaml
echo "Scrutiny will read these USB disks with -d sat:"; grep device: scrutiny/config/collector.yaml || echo "  (none found)"

# ZimaOS: root's home is on the read-only system disk; give docker a writable config dir.
if ! mkdir -p "${DOCKER_CONFIG:-$HOME/.docker}" 2>/dev/null; then export DOCKER_CONFIG=/DATA/.docker; mkdir -p "$DOCKER_CONFIG"; fi

if docker compose version >/dev/null 2>&1; then DC="docker compose"; else DC="docker-compose"; fi
# Run the stack from ZimaOS's app folder so it shows as a dashboard tile (ZimaOS only
# lists compose apps under /var/lib/casaos/apps). Paths are made absolute so the
# ZimaOS start/stop buttons work; all data stays in this folder.
DIR="$PWD"; APPDIR=/var/lib/casaos/apps/drive-monitor
mkdir -p "$APPDIR"
sed -e "s#\./#$DIR/#g" -e "s#env_file: \.env#env_file: $DIR/.env#" -e "s#\${TZ:-UTC}#${TZ:-UTC}#" -e "s#\${HOST_NAME:-zimaos}#$(hostname)#" \
  docker-compose.yml > "$APPDIR/docker-compose.yml"
$DC -f "$APPDIR/docker-compose.yml" --env-file .env up -d --build --remove-orphans

# Scrutiny: judge only critical SMART attributes (Seagate's vendor-encoded ones cause
# false alarms) and don't repeat the same alert every collection — md-watch's
# check_sectors.sh alerts whenever a bad-sector count actually goes up.
for i in $(seq 30); do curl -sf localhost:8090/api/health >/dev/null && break; sleep 2; done
if cur=$(curl -sf localhost:8090/api/settings) \
  && new=$(printf '%s' "$cur" | sed -E 's/^\{"settings"://; s/,"success":true\}$//; s/"status_filter_attributes":[0-9]+/"status_filter_attributes":1/; s/"repeat_notifications":(true|false)/"repeat_notifications":false/') \
  && curl -sf -X POST -H 'Content-Type: application/json' -d "$new" localhost:8090/api/settings >/dev/null
then echo "Scrutiny: critical attributes only, no repeated alerts."
else echo "WARNING: could not apply Scrutiny settings; set them in the dashboard (Settings)."; fi

sleep 3
docker exec md-watch bash -c '. /app/lib/notify.sh; notify default "Drive monitor installed" "$(hostname): md-watch and Scrutiny are running. Expect a quiet \"alive\" ping daily at 09:00 UTC and a full check on Mondays." white_check_mark' \
  && echo "Test notification sent." || echo "WARNING: test notification failed — check internet access / NTFY_TOPIC."
echo
echo "Subscribe in the ntfy app to:  https://ntfy.sh/${NTFY_TOPIC}"
ip=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')
echo "Scrutiny dashboard:            http://${ip:-<server-ip>}:8090"
