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
