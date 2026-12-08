#!/usr/bin/env bash
# Hourly: alert when a drive's bad-sector counters go UP (the classic early sign
# of a failing drive). Steady non-zero counts stay quiet; the weekly heartbeat shows them.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/smart.sh"
STATE_DIR="${STATE_DIR:-/state}"; mkdir -p "$STATE_DIR"; rc=0; host=$(hostname)
ATTRS="5 187 197 198"
name() { case "$1" in 5) echo reallocated ;; 187) echo reported-uncorrectable ;; 197) echo pending ;; 198) echo offline-uncorrectable ;; esac; }

for d in $(disks_list); do
  dev="${d%%:*}"; type="${d#*:}"
  out=$("${SMARTCTL:-smartctl}" -A -d "$type" "/dev/$dev" 2>&1) || true
  now=""
  for a in $ATTRS; do v=$(smart_attr_raw "$out" "$a"); [ -n "$v" ] && now+="$a=$v "; done
  now="${now% }"
  [ -n "$now" ] || continue                     # unreadable or no such attributes
  f="$STATE_DIR/sectors.$dev"
  if [ ! -f "$f" ]; then echo "$now" > "$f"; continue; fi
  prev=$(cat "$f"); changes=""; prio=""
  for kv in $now; do
    a="${kv%%=*}"; v="${kv#*=}"
    p=$(printf '%s\n' $prev | sed -n "s/^$a=//p")
    if [ -n "$p" ] && [ "$v" -gt "$p" ]; then
      changes+="$(name "$a") $p → $v, "
      if [ "$a" = 5 ]; then prio="${prio:-high}"; else prio=urgent; fi
    fi
  done
  if [ -n "$changes" ]; then
    if notify "$prio" "$dev: bad sectors increased" "$host: /dev/$dev ${changes%, }. A rising count means the drive is wearing out; plan a replacement." "warning"
    then echo "$now" > "$f"; else rc=1; fi
  else
    echo "$now" > "$f"                           # unchanged or decreased: update baseline
  fi
done
exit $rc
