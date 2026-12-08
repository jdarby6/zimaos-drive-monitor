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
# /sys/block/sd* disk, using smartctl type "sat" for USB-attached ones.
disks_list() {
  if [ -n "${DISKS:-}" ] && [ "$DISKS" != auto ]; then echo "$DISKS"; return; fi
  local p dev out=""
  for p in "${SYSFS_ROOT:-/sys}"/block/sd*; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    dev="${p##*/}"
    case "$(readlink "$p")" in */usb*) out+="$dev:sat " ;; *) out+="$dev:auto " ;; esac
  done
  echo "${out% }"
}
