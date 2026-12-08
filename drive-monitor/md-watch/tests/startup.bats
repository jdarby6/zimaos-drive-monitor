load helpers

setup() {
  common_setup
  export FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"; mkdir -p "$FAKE_SMART_DIR"
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl" DISKS="sdb:sat sdc:sat"
  export MD=md0 MDSTAT="$BATS_TEST_TMPDIR/mdstat" RETRY_DELAY=0
  cp "$FIXTURES/mdstat/clean" "$MDSTAT"
}

@test "startup notice reports array state and disks" {
  run startup_notify.sh; [ "$status" -eq 0 ]
  [[ "$(notify_log)" == "NOTIFY|default|Drive monitor started|"*"md0: clean"*"sdb sdc"* ]]
}
@test "startup notice is high priority when array not clean" {
  cp "$FIXTURES/mdstat/degraded" "$MDSTAT"; startup_notify.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor started — ATTENTION|"*"md0: degraded"* ]]
}
@test "startup notice gives up after retries when ntfy unreachable" {
  NOTIFY_FAIL=1 RETRIES=3 run startup_notify.sh
  [ "$status" -ne 0 ]; [[ "$output" == *"gave up after 3"* ]]
}
