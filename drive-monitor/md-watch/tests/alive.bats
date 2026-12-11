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

@test "DAILY_ALIVE=no: no ping when everything is clean" {
  DAILY_ALIVE=no run alive.sh; [ "$status" -eq 0 ]
  [ -z "$(notify_log)" ]
}
@test "DAILY_ALIVE=no: still escalates when an array is not clean" {
  cp "$FIXTURES/mdstat/degraded" "$MDSTAT"
  DAILY_ALIVE=no run alive.sh; [ "$status" -eq 0 ]
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: alive — ATTENTION|"* ]]
}
@test "DAILY_ALIVE=yes (default) keeps the ping" {
  DAILY_ALIVE=yes alive.sh
  [[ "$(notify_log)" == "NOTIFY|low|Drive monitor: alive|"* ]]
}
