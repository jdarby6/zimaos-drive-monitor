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
$DC up -d --build

sleep 3
docker exec md-watch bash -c '. /app/lib/notify.sh; notify default "Drive monitor installed" "$(hostname): md-watch and Scrutiny are running. You will get a weekly OK every Monday 09:00." white_check_mark' \
  && echo "Test notification sent." || echo "WARNING: test notification failed — check internet access / NTFY_TOPIC."
echo
echo "Subscribe in the ntfy app to:  https://ntfy.sh/${NTFY_TOPIC}"
echo "Scrutiny dashboard:            http://$(hostname -I 2>/dev/null | awk '{print $1}'):8090"
