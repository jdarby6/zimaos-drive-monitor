#!/usr/bin/env bash
# Monthly: start an md "check" scrub if the array is clean and idle.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"
MD="${MD:-md0}"; MDSTAT="${MDSTAT:-/proc/mdstat}"; SYSFS_MD="${SYSFS_MD:-/sys/block/$MD/md}"
state=$(md_state "$MDSTAT" "$MD")
if [ "$state" != clean ]; then
  notify default "scrub skipped: $MD not clean ($state)" "$(hostname): monthly scrub not started." "fast_forward"; exit 0
fi
action=$(cat "$SYSFS_MD/sync_action")
if [ "$action" != idle ]; then
  notify default "scrub skipped: $MD busy ($action)" "$(hostname): monthly scrub not started." "fast_forward"; exit 0
fi
echo check > "$SYSFS_MD/sync_action"   # check_array.sh reports start/finish
