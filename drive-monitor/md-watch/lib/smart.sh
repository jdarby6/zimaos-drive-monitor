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
