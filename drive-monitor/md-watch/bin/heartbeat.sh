#!/usr/bin/env bash
# Weekly: one summary push, so silence means the monitor itself is broken.
set -u
LIB_DIR="${LIB_DIR:-/app/lib}"; . "$LIB_DIR/notify.sh"; . "$LIB_DIR/mdstat.sh"; . "$LIB_DIR/smart.sh"
MD="${MD:-md0}"; MDSTAT="${MDSTAT:-/proc/mdstat}"
ok=1; state=$(md_state "$MDSTAT" "$MD"); [ "$state" = clean ] || ok=0
body="$MD: $state $(md_members "$MDSTAT" "$MD")"
disks=$(disks_list)
[ -n "$disks" ] || { ok=0; body+=$'\n'"no disks detected"; }
for d in $disks; do
  dev="${d%%:*}"; type="${d#*:}"
  if t=$(smart_temp "$dev" "$type"); then
    top=$(selftest_top "$dev" "$type"); st="${top%|*}"
    [ "$t" -gt "${TEMP_MAX:-55}" ] && ok=0
    selftest_is_failure "$st" && ok=0
    attrs=$("${SMARTCTL:-smartctl}" -A -d "$type" "/dev/$dev" 2>&1); bad=""
    for kv in 5:reallocated 197:pending 198:offline-uncorrectable 187:reported-uncorrectable; do
      v=$(smart_attr_raw "$attrs" "${kv%%:*}"); [ -n "$v" ] && [ "$v" -gt 0 ] && bad+="${kv#*:} $v, "
    done
    body+=$'\n'"$dev ${t}°C — last self-test: ${st:-none yet}${bad:+ — bad sectors: ${bad%, }}"
  else
    ok=0; body+=$'\n'"$dev unreadable"
  fi
done
if [ $ok = 1 ]; then notify default "Drive monitor: weekly OK" "$body" "white_check_mark"
else notify high "Drive monitor: weekly — ATTENTION" "$body" "warning"; fi
