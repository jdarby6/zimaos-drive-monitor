load helpers

setup() {
  common_setup
  source "$ROOT/lib/mdstat.sh"
  export MD=auto MDSTAT="$BATS_TEST_TMPDIR/mdstat" SYSFS_ROOT="$BATS_TEST_TMPDIR/sys" DISKS="sdb:sat"
  for a in md0 md1; do mkdir -p "$SYSFS_ROOT/block/$a/md"; echo idle > "$SYSFS_ROOT/block/$a/md/sync_action"; echo 0 > "$SYSFS_ROOT/block/$a/md/mismatch_cnt"; done
  cp "$FIXTURES/mdstat/two_arrays" "$MDSTAT"
}

@test "md_list auto finds every array, sorted" { run md_list "$MDSTAT"; [ "$output" = "md0 md1" ]; }
@test "md_list honours an explicit list" { MD="md7 md0" run md_list "$MDSTAT"; [ "$output" = "md7 md0" ]; }
@test "md_list remembers an array that vanished" {
  md_list "$MDSTAT" >/dev/null
  cp "$FIXTURES/mdstat/clean" "$MDSTAT"            # md1 gone
  run md_list "$MDSTAT"; [ "$output" = "md0 md1" ]
}
@test "md_sysfs uses SYSFS_ROOT" { run md_sysfs md1; [ "$output" = "$SYSFS_ROOT/block/md1/md" ]; }

@test "check_array alerts for the degraded second array only" {
  run check_array.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|urgent|md1 DEGRADED|"*"[_U]"* ]]
  [ "$(cat "$STATE_DIR/md0.state")" = clean ]
}
@test "check_array alerts when a seen array disappears" {
  cp "$FIXTURES/mdstat/clean" "$MDSTAT"; cp "$FIXTURES/mdstat/two_arrays" "$BATS_TEST_TMPDIR/two"
  MDSTAT="$BATS_TEST_TMPDIR/two" check_array.sh; : > "$STATE_DIR/notify.log"
  run check_array.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|md1 missing/inactive|"* ]]
}
@test "scrub starts a check on each clean array, skips the degraded one" {
  run scrub.sh
  [ "$(cat "$SYSFS_ROOT/block/md0/md/sync_action")" = check ]
  [ "$(cat "$SYSFS_ROOT/block/md1/md/sync_action")" = idle ]
  [[ "$(notify_log)" == *"scrub skipped: md1 not clean (degraded)"* ]]
}
@test "alive lists every array and escalates" {
  alive.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: alive — ATTENTION|"*"md0: clean"*"md1: degraded"* ]]
}
@test "heartbeat lists every array" {
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl" FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"; mkdir -p "$FAKE_SMART_DIR"
  heartbeat.sh
  [[ "$(notify_log)" == *"md0: clean"*"md1: degraded"* ]]
}
@test "startup notice lists every array" {
  RETRY_DELAY=0 startup_notify.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor started — ATTENTION|"*"md0: clean"*"md1: degraded"* ]]
}
@test "no arrays at all is reported, not silent" {
  cp "$FIXTURES/mdstat/absent" "$MDSTAT"; alive.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: alive — ATTENTION|"*"no md arrays found"* ]]
}
