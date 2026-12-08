#!/usr/bin/env bash
# On container start (e.g. after a reboot): one push saying the monitor is back,
# with array state and detected disks. Retries while the network comes up.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"; . "$LIB_DIR/smart.sh"
MD="${MD:-md0}"; MDSTAT="${MDSTAT:-/proc/mdstat}"
RETRIES="${RETRIES:-20}"; RETRY_DELAY="${RETRY_DELAY:-15}"
state=$(md_state "$MDSTAT" "$MD")
disks=$(for d in $(disks_list); do printf '%s ' "${d%%:*}"; done)
body="$(hostname): monitoring is running.
$MD: $state $(md_members "$MDSTAT" "$MD")
disks: ${disks% }"
if [ "$state" = clean ]; then p=default; t="Drive monitor started"; else p=high; t="Drive monitor started — ATTENTION"; fi
for i in $(seq "$RETRIES"); do
  notify "$p" "$t" "$body" "arrows_counterclockwise" && exit 0
  sleep "$RETRY_DELAY"
done
echo "startup_notify: gave up after $RETRIES attempts" >&2
exit 1
