load helpers

setup() {
  common_setup
  source "$ROOT/lib/smart.sh"
  export FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"; mkdir -p "$FAKE_SMART_DIR"
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl"
  export DISKS="sda:auto sdb:sat"
  cp "$FIXTURES/smart/attrs_ssd_29c.txt" "$FAKE_SMART_DIR/sda.txt"
}

@test "smart_temp reads HDD attribute 194" {
  cp "$FIXTURES/smart/attrs_48c.txt" "$FAKE_SMART_DIR/sdb.txt"
  run smart_temp sdb sat; [ "$output" = 48 ]
}
@test "smart_temp reads SSD attribute 194" { run smart_temp sda auto; [ "$output" = 29 ]; }
@test "smart_temp falls back to 190" {
  cp "$FIXTURES/smart/attrs_190only.txt" "$FAKE_SMART_DIR/sdb.txt"
  run smart_temp sdb sat; [ "$output" = 44 ]
}
@test "smart_temp fails on unreadable drive" { run smart_temp sdz sat; [ "$status" -ne 0 ]; }

@test "48C: no alert" {
  cp "$FIXTURES/smart/attrs_48c.txt" "$FAKE_SMART_DIR/sdb.txt"
  run check_temps.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]
}
@test "57C alerts high once within window" {
  cp "$FIXTURES/smart/attrs_57c.txt" "$FAKE_SMART_DIR/sdb.txt"
  check_temps.sh; check_temps.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|high|sdb hot: 57°C|"* ]]
}
@test "57C alerts again after window expires" {
  cp "$FIXTURES/smart/attrs_57c.txt" "$FAKE_SMART_DIR/sdb.txt"
  check_temps.sh; touch -d '@1' "$STATE_DIR/rl.temp.sdb"; check_temps.sh
  [ "$(notify_log | wc -l)" -eq 2 ]
}
@test "unreadable drive alerts urgent naming device, rate-limited" {
  check_temps.sh; check_temps.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|urgent|cannot read sdb|"* ]]
}
@test "failed notify does not consume rate limit" {
  cp "$FIXTURES/smart/attrs_57c.txt" "$FAKE_SMART_DIR/sdb.txt"
  NOTIFY_FAIL=1 check_temps.sh || true
  check_temps.sh
  [[ "$(notify_log)" == "NOTIFY|high|sdb hot: 57°C|"* ]]
}
