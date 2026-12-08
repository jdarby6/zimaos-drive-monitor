#!/usr/bin/env bash
# Every 5 min: alert when md array state *kind* changes.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"
. "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"
MD="${MD:-md0}"; MDSTAT="${MDSTAT:-/proc/mdstat}"
SYSFS_MD="${SYSFS_MD:-/sys/block/$MD/md}"; STATE_DIR="${STATE_DIR:-/state}"
mkdir -p "$STATE_DIR"
state_file="$STATE_DIR/$MD.state"

now=$(md_state "$MDSTAT" "$MD"); kind="${now%%:*}"; pct="${now#*:}"
prev=$(cat "$state_file" 2>/dev/null || true)
[ "$kind" = "$prev" ] && exit 0

members=$(md_members "$MDSTAT" "$MD"); host=$(hostname)
case "$kind" in
  degraded)   notify urgent "$MD DEGRADED" "$host: $MD has lost a drive $members. Replace the failed drive soon; the array has no redundancy now." "rotating_light" ;;
  recovering) notify urgent "$MD rebuilding" "$host: $MD is rebuilding ($pct% done) $members. Avoid heavy use until it finishes." "warning" ;;
  missing|inactive) notify urgent "$MD missing/inactive" "$host: $MD is $kind. Check the DAS power and USB cable; do NOT re-create the array." "rotating_light" ;;
  resyncing)  notify high "$MD resync started" "$host: $MD started a resync ($pct%). Usually after an unclean shutdown." "warning" ;;
  checking)   notify default "$MD scrub started" "$host: $MD integrity check started." "mag" ;;
  clean)
    if [ "$prev" = checking ]; then
      mm=$(cat "$SYSFS_MD/mismatch_cnt" 2>/dev/null || echo "?")
      if [ "$mm" = 0 ]; then p=default; else p=high; fi
      notify "$p" "$MD scrub finished" "$host: $MD scrub finished, mismatch_cnt=$mm." "white_check_mark"
    elif [ -z "$prev" ]; then
      true   # first run, healthy: nothing to say
    else
      notify default "$MD healthy again" "$host: $MD is clean $members (was: $prev)." "white_check_mark"
    fi ;;
esac || exit 1
echo "$kind" > "$state_file"
