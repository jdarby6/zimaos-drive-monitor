#!/usr/bin/env bash
# Every 30 min: alert on hot or unreadable drives (max once per 6 h each).
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"
. "$LIB_DIR/notify.sh"; . "$LIB_DIR/smart.sh"
STATE_DIR="${STATE_DIR:-/state}"; TEMP_MAX="${TEMP_MAX:-55}"; WINDOW=21600
mkdir -p "$STATE_DIR"; rc=0; host=$(hostname)
for d in ${DISKS:?DISKS not set}; do
  dev="${d%%:*}"; type="${d#*:}"
  if ! t=$(smart_temp "$dev" "$type"); then
    rate_limited "read.$dev" $WINDOW && continue
    if notify urgent "cannot read $dev" "$host: smartctl could not read /dev/$dev. The drive or the DAS USB link may have dropped." "rotating_light"
    then rate_mark "read.$dev"; else rc=1; fi
    continue
  fi
  if [ "$t" -gt "$TEMP_MAX" ]; then
    rate_limited "temp.$dev" $WINDOW && continue
    if notify high "$dev hot: ${t}°C" "$host: /dev/$dev is at ${t}°C (limit ${TEMP_MAX}°C). Check DAS airflow/fan." "thermometer"
    then rate_mark "temp.$dev"; else rc=1; fi
  fi
done
exit $rc
