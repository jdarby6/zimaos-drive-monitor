# _md_block <mdstat_file> <md_name>: prints the lines describing one array.
_md_block() {
  awk -v md="$2" '$1==md && $2==":" {on=1} on && /^$/ {exit} on' "$1" 2>/dev/null
}

# md_state <mdstat_file> <md_name>
# Prints: clean | degraded | recovering:<pct> | resyncing:<pct> |
#         checking:<pct> | inactive | missing
md_state() {
  local block op pct
  block=$(_md_block "$1" "$2")
  if [ -z "$block" ]; then echo missing; return; fi
  if printf '%s\n' "$block" | head -1 | grep -q ': inactive'; then echo inactive; return; fi
  for op in recovery:recovering resync:resyncing check:checking reshape:resyncing repair:checking; do
    pct=$(printf '%s\n' "$block" | sed -n "s/.* ${op%%:*} *= *\([0-9.]*\)%.*/\1/p" | head -1)
    if [ -n "$pct" ]; then echo "${op#*:}:$pct"; return; fi
    # e.g. "resync=PENDING" / "resync=DELAYED"
    if printf '%s\n' "$block" | grep -q "${op%%:*}=\(PENDING\|DELAYED\)"; then echo "${op#*:}:0"; return; fi
  done
  if printf '%s\n' "$block" | grep -q '\[[U_]*_[U_]*\]'; then echo degraded; else echo clean; fi
}

# md_members <mdstat_file> <md_name>: prints e.g. "[4/3] [UUU_]"
md_members() {
  _md_block "$1" "$2" | grep -o '\[[0-9]*/[0-9]*\] \[[U_]*\]' | head -1
}

# md_list <mdstat_file>: arrays to watch. $MD if set (space-separated, not "auto"),
# else every array in mdstat plus any seen on an earlier run ($STATE_DIR/arrays.seen),
# so an array that vanishes is reported "missing" instead of silently dropping out.
md_list() {
  if [ -n "${MD:-}" ] && [ "$MD" != auto ]; then echo "$MD"; return; fi
  local seen="${STATE_DIR:-/state}/arrays.seen" cur all
  cur=$(awk '$2==":" && $1 ~ /^md/ {print $1}' "$1" 2>/dev/null)
  all=$( { printf '%s\n' $cur; cat "$seen" 2>/dev/null; } | awk 'NF && !s[$1]++' | sort)
  [ -n "$all" ] && mkdir -p "$(dirname "$seen")" && printf '%s\n' "$all" > "$seen"
  echo $all
}

# md_sysfs <md>: the array's md sysfs directory.
md_sysfs() { echo "${SYSFS_ROOT:-/sys}/block/$1/md"; }

# md_summary <mdstat_file>: one "mdX: state [members]" line per array.
# Returns 1 if any array is not clean, or if there are none at all.
md_summary() {
  local a s ok=0 arrays
  arrays=$(md_list "$1")
  if [ -z "$arrays" ]; then echo "no md arrays found"; return 1; fi
  for a in $arrays; do
    s=$(md_state "$1" "$a"); [ "$s" = clean ] || ok=1
    echo "$a: $s $(md_members "$1" "$a")" | sed 's/ $//'
  done
  return $ok
}
