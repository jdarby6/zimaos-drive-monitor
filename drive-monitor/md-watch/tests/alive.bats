load helpers

setup() {
  common_setup
  export DISKS="sda:auto sdb:sat sdc:sat" MD=md0 MDSTAT="$BATS_TEST_TMPDIR/mdstat"
  cp "$FIXTURES/mdstat/clean" "$MDSTAT"
}

@test "daily alive ping is low priority with array state and drive count" {
  run alive.sh; [ "$status" -eq 0 ]
  [[ "$(notify_log)" == "NOTIFY|low|Drive monitor: alive|"*"md0: clean"*"3 drives"* ]]
}
@test "daily alive ping escalates when array not clean" {
  cp "$FIXTURES/mdstat/degraded" "$MDSTAT"; alive.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: alive — ATTENTION|"*"md0: degraded"* ]]
}
@test "daily alive ping fails loudly when ntfy unreachable" {
  NOTIFY_FAIL=1 run alive.sh; [ "$status" -eq 1 ]
}
