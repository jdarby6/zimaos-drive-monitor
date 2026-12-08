#!/usr/bin/env bash
# start_selftest.sh short|long — start SMART self-tests on every disk.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/smart.sh"
kind="${1:-}"
case "$kind" in short|long) ;; *) echo "usage: start_selftest.sh short|long" >&2; exit 2 ;; esac
started=(); failed=()
for d in $(disks_list); do
  dev="${d%%:*}"; type="${d#*:}"
  if "${SMARTCTL:-smartctl}" -t "$kind" -d "$type" "/dev/$dev" >/dev/null 2>&1
  then started+=("$dev"); else failed+=("$dev"); fi
done
rc=0
if [ ${#failed[@]} -gt 0 ]; then
  notify urgent "self-test failed to start" "$(hostname): could not start $kind self-test on: ${failed[*]}" "rotating_light" || rc=1
fi
if [ ${#started[@]} -gt 0 ]; then
  notify default "SMART $kind self-tests started" "$(hostname): started on ${started[*]}. Results are checked daily at 12:00." "hourglass" || rc=1
fi
exit $rc
