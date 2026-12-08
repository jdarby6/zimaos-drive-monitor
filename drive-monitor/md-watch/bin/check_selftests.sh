#!/usr/bin/env bash
# Daily: alert once per failed SMART self-test entry.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/smart.sh"
STATE_DIR="${STATE_DIR:-/state}"; mkdir -p "$STATE_DIR"; rc=0
for d in ${DISKS:?DISKS not set}; do
  dev="${d%%:*}"; type="${d#*:}"
  top=$(selftest_top "$dev" "$type") || continue   # unreadable: check_temps alerts on that
  [ -n "$top" ] || continue
  status="${top%|*}"; hours="${top##*|}"
  case "$status" in *failure*|*Fatal*|*"unknown error"*) ;; *) continue ;; esac
  [ "$(cat "$STATE_DIR/selftest.$dev" 2>/dev/null)" = "$hours" ] && continue
  if notify urgent "$dev self-test FAILED" "$(hostname): /dev/$dev self-test at ${hours}h: $status. Plan to replace this drive." "rotating_light"
  then echo "$hours" > "$STATE_DIR/selftest.$dev"; else rc=1; fi
done
exit $rc
