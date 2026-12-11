#!/usr/bin/env bash
# Daily (Tue-Sun): a quiet one-line "still running" ping. Monday's full
# heartbeat.sh doubles as that day's ping. Escalates if the array isn't clean.
# DAILY_ALIVE=no: skip the quiet ping (e.g. with a Healthchecks dead-man switch);
# the ATTENTION version is still sent.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"; . "$LIB_DIR/smart.sh"
MDSTAT="${MDSTAT:-/proc/mdstat}"
ok=1; arrays=$(md_summary "$MDSTAT") || ok=0
n=0; for d in $(disks_list); do n=$((n + 1)); done
body="$(hostname): $(printf '%s\n' "$arrays" | paste -sd ';' - | sed 's/;/; /g') · $n drives watched"
if [ $ok = 1 ]; then [ "${DAILY_ALIVE:-yes}" = no ] && exit 0; notify low "Drive monitor: alive" "$body" "green_heart"
else notify high "Drive monitor: alive — ATTENTION" "$body" "warning"; fi || exit 1
