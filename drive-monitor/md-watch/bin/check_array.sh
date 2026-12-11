#!/usr/bin/env bash
# Every 5 min: alert when an md array's state *kind* changes (each array in md_list).
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"
. "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"; . "$LIB_DIR/smart.sh"
MDSTAT="${MDSTAT:-/proc/mdstat}"; STATE_DIR="${STATE_DIR:-/state}"
REPEAT=86400   # re-send urgent states daily, in case a push was missed
mkdir -p "$STATE_DIR"; host=$(hostname)

check_one() {
  local MD="$1" state_file="$STATE_DIR/$1.state" now kind pct prev members p mm
  now=$(md_state "$MDSTAT" "$MD"); kind="${now%%:*}"; pct="${now#*:}"
  prev=$(cat "$state_file" 2>/dev/null || true)
  members=$(md_members "$MDSTAT" "$MD")

  if [ "$kind" = "$prev" ]; then
    case "$kind" in degraded|missing|inactive) ;; *) return 0 ;; esac
    rate_limited "array.$MD" $REPEAT && return 0
    case "$kind" in
      degraded) notify urgent "$MD STILL DEGRADED" "$host: $MD is still missing a drive $members. Replace it soon." "rotating_light" ;;
      *)        notify urgent "$MD STILL missing/inactive" "$host: $MD is still $kind. Check the drives' power and cables." "rotating_light" ;;
    esac && rate_mark "array.$MD"
    return
  fi

  case "$kind" in
    degraded)   notify urgent "$MD DEGRADED" "$host: $MD has lost a drive $members. Replace the failed drive soon; the array has no redundancy now." "rotating_light" ;;
    recovering) notify urgent "$MD rebuilding" "$host: $MD is rebuilding ($pct% done) $members. Avoid heavy use until it finishes." "warning" ;;
    missing|inactive) notify urgent "$MD missing/inactive" "$host: $MD is $kind. Check the drives' power and cables; do NOT re-create the array." "rotating_light" ;;
    resyncing)  notify high "$MD resync started" "$host: $MD started a resync ($pct%). Usually after an unclean shutdown." "warning" ;;
    checking)   notify default "$MD scrub started" "$host: $MD integrity check started." "mag" ;;
    clean)
      if [ "$prev" = checking ]; then
        mm=$(cat "$(md_sysfs "$MD")/mismatch_cnt" 2>/dev/null || echo "?")
        if [ "$mm" = 0 ]; then p=default; else p=high; fi
        notify "$p" "$MD scrub finished" "$host: $MD scrub finished, mismatch_cnt=$mm." "white_check_mark"
      elif [ -z "$prev" ]; then
        true   # first run, healthy: nothing to say
      else
        notify default "$MD healthy again" "$host: $MD is clean $members (was: $prev)." "white_check_mark"
      fi ;;
  esac || return 1
  case "$kind" in degraded|missing|inactive) rate_mark "array.$MD" ;; esac
  echo "$kind" > "$state_file"
}

rc=0
for md in $(md_list "$MDSTAT"); do check_one "$md" || rc=1; done
exit $rc
