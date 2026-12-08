# smart_temp <dev> <type>: prints integer °C from attr 194 (fallback 190); 1 if unreadable.
smart_temp() {
  local out t
  out=$("${SMARTCTL:-smartctl}" -A -d "$2" "/dev/$1" 2>&1) || true
  t=$(printf '%s\n' "$out" | awk '$1=="194"{print $10; exit}')
  [ -n "$t" ] || t=$(printf '%s\n' "$out" | awk '$1=="190"{print $10; exit}')
  case "$t" in ''|*[!0-9]*) return 1 ;; esac
  echo "$t"
}

# rate_limited <key> <seconds>: 0 if an alert for <key> was sent within <seconds>.
rate_limited() {
  local f="$STATE_DIR/rl.$1" now then
  [ -f "$f" ] || return 1
  now=$(date +%s); then=$(stat -c %Y "$f" 2>/dev/null || echo 0)
  [ $((now - then)) -lt "$2" ]
}

# rate_mark <key>: record that an alert for <key> was just sent.
rate_mark() { touch "$STATE_DIR/rl.$1"; }

# selftest_top <dev> <type>: prints "<status>|<lifetime_hours>" for the newest
# self-test log entry, or nothing if no tests are logged. 1 if unreadable.
selftest_top() {
  local out
  out=$("${SMARTCTL:-smartctl}" -l selftest -d "$2" "/dev/$1" 2>&1) || true
  printf '%s\n' "$out" | grep -q 'Self-test log\|No self-tests have been logged' || return 1
  printf '%s\n' "$out" | sed -nE 's/^# *1 +[A-Za-z]+ +[a-z]+ +(.*[^ ]) +[0-9]+% +([0-9]+) .*/\1|\2/p' | head -1
}

# disks_list: prints "dev:type ..." — $DISKS if set (and not "auto"), else every
# /sys/block/sd* disk (smartctl type "sat" for USB-attached ones), plus any disk
# seen on an earlier run (kept in $STATE_DIR/disks.seen) so a drive that drops
# off the bus is still checked — and reported as unreadable — instead of
# silently vanishing. Delete disks.seen (install.sh does) to forget old disks.
disks_list() {
  if [ -n "${DISKS:-}" ] && [ "$DISKS" != auto ]; then echo "$DISKS"; return; fi
  local p dev seen="${STATE_DIR:-/state}/disks.seen" cur=""
  for p in "${SYSFS_ROOT:-/sys}"/block/sd*; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    dev="${p##*/}"
    case "$(readlink "$p")" in */usb*) cur+="$dev:sat"$'\n' ;; *) cur+="$dev:auto"$'\n' ;; esac
  done
  # union by device name; current type wins over remembered type
  all=$( { printf '%s' "$cur"; cat "$seen" 2>/dev/null; } | awk -F: 'NF==2 && !s[$1]++' | sort)
  [ -n "$all" ] && mkdir -p "$(dirname "$seen")" && printf '%s\n' "$all" > "$seen"
  echo $all
}

# selftest_is_failure <status>: 0 if a self-test status means trouble.
# Allow-list of harmless statuses; anything unrecognised counts as a failure.
selftest_is_failure() {
  case "$1" in
    "Completed without error"|*"in progress"*|"Aborted by host"|Interrupted*|"") return 1 ;;
    *) return 0 ;;
  esac
}

# smart_attr_raw <smartctl -A output> <attr id>: first number of the raw value, or nothing.
smart_attr_raw() {
  printf '%s\n' "$1" | awk -v id="$2" '$1==id { if ($10 ~ /^[0-9]+$/) print $10; exit }'
}
