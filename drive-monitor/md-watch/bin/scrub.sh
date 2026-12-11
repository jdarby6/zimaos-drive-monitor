#!/usr/bin/env bash
# Monthly: start an md "check" scrub on every array that is clean and idle.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"
MDSTAT="${MDSTAT:-/proc/mdstat}"; host=$(hostname); rc=0
for MD in $(md_list "$MDSTAT"); do
  sys=$(md_sysfs "$MD"); state=$(md_state "$MDSTAT" "$MD")
  if [ "$state" != clean ]; then
    notify default "scrub skipped: $MD not clean ($state)" "$host: monthly scrub not started." "fast_forward"; continue
  fi
  action=$(cat "$sys/sync_action" 2>/dev/null)
  if [ "$action" != idle ]; then
    notify default "scrub skipped: $MD busy ($action)" "$host: monthly scrub not started." "fast_forward"; continue
  fi
  # check_array.sh reports start/finish; here we only catch a refused write.
  if ! { echo check > "$sys/sync_action"; } 2>/dev/null; then
    notify high "$MD scrub failed to start" "$host: could not write $sys/sync_action. Monthly scrubs are not running."
    rc=1
  fi
done
exit $rc
