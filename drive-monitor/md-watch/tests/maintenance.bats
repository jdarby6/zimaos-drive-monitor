load helpers

setup() {
  common_setup
  export FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"; mkdir -p "$FAKE_SMART_DIR"
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl"
  export DISKS="sdb:sat"
  export MD=md0 MDSTAT="$BATS_TEST_TMPDIR/mdstat" SYSFS_ROOT="$BATS_TEST_TMPDIR/sys" SYSFS_MD="$BATS_TEST_TMPDIR/sys/block/md0/md"
  mkdir -p "$SYSFS_MD"; echo idle > "$SYSFS_MD/sync_action"
  cp "$FIXTURES/mdstat/clean" "$MDSTAT"
  cp "$FIXTURES/smart/attrs_48c.txt" "$FAKE_SMART_DIR/sdb.txt"
}
log_is() { cp "$FIXTURES/smart/selftest_$1.txt" "$FAKE_SMART_DIR/sdb.selftest.txt"; }

# --- start_selftest ---
@test "start_selftest short runs smartctl -t short with device type" {
  touch "$FAKE_SMART_DIR/sdb.ok"
  run start_selftest.sh short; [ "$status" -eq 0 ]
  grep -q -- "-t short -d sat /dev/sdb" "$FAKE_SMART_DIR/calls.log"
  [[ "$(notify_log)" == "NOTIFY|default|SMART short self-tests started|"*sdb* ]]
}
@test "start_selftest alerts urgent when a drive can't start" {
  run start_selftest.sh long
  [[ "$(notify_log)" == *"NOTIFY|urgent|self-test failed to start|"*sdb* ]]
}
@test "start_selftest rejects bad kind" { run start_selftest.sh bogus; [ "$status" -eq 2 ]; [[ "$output" == *usage* ]]; }

# --- check_selftests ---
@test "failed self-test alerts urgent once" {
  log_is failed; check_selftests.sh; check_selftests.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb self-test FAILED|"*"read failure"* ]]
}
@test "passing self-test: no alert" { log_is ok; run check_selftests.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]; }
@test "running self-test: no alert" { log_is running; run check_selftests.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]; }
@test "no self-tests logged: no alert" { log_is none; run check_selftests.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]; }
@test "aborted self-test: no alert" { log_is aborted; run check_selftests.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]; }
@test "failed notify leaves failure un-acknowledged" {
  log_is failed; NOTIFY_FAIL=1 check_selftests.sh || true; check_selftests.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb self-test FAILED|"* ]]
}

# --- scrub ---
@test "scrub writes check when idle and clean" {
  run scrub.sh; [ "$status" -eq 0 ]
  [ "$(cat "$SYSFS_MD/sync_action")" = check ]
}
@test "scrub skips when md busy" {
  echo recover > "$SYSFS_MD/sync_action"; run scrub.sh
  [ "$(cat "$SYSFS_MD/sync_action")" = recover ]
  [[ "$(notify_log)" == "NOTIFY|default|scrub skipped: md0 busy (recover)|"* ]]
}
@test "scrub skips when array degraded" {
  cp "$FIXTURES/mdstat/degraded" "$MDSTAT"; run scrub.sh
  [ "$(cat "$SYSFS_MD/sync_action")" = idle ]
  [[ "$(notify_log)" == "NOTIFY|default|scrub skipped: md0 not clean (degraded)|"* ]]
}

# --- heartbeat ---
@test "heartbeat summarises array, temps, self-tests" {
  log_is ok; run heartbeat.sh; [ "$status" -eq 0 ]
  l="$(notify_log)"
  [[ "$l" == "NOTIFY|default|Drive monitor: weekly OK|"* ]]
  [[ "$l" == *"md0: clean"* ]]; [[ "$l" == *"sdb 48°C"* ]]; [[ "$l" == *"Completed without error"* ]]
}
@test "heartbeat flags attention when array not clean" {
  log_is ok; cp "$FIXTURES/mdstat/degraded" "$MDSTAT"; heartbeat.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: weekly — ATTENTION|"*"md0: degraded"* ]]
}
@test "heartbeat shows unreadable drive" {
  rm "$FAKE_SMART_DIR/sdb.txt"; heartbeat.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: weekly — ATTENTION|"*"sdb unreadable"* ]]
}

@test "heartbeat flags attention when no disks detected" {
  export DISKS=auto SYSFS_ROOT="$BATS_TEST_TMPDIR/emptysys"; mkdir -p "$SYSFS_ROOT/block"
  heartbeat.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: weekly — ATTENTION|"*"no disks detected"* ]]
}

@test "self-test 'handling damage' status alerts urgent" {
  log_is damage; run check_selftests.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb self-test FAILED|"*"handling damage"* ]]
}
@test "scrub alerts high when sync_action write fails" {
  # run as an unprivileged user so the read-only sync_action really refuses the write
  chmod 444 "$SYSFS_MD/sync_action"
  export STATE_DIR=/tmp/scrubstate; mkdir -p "$STATE_DIR"; chmod 777 "$STATE_DIR"
  chmod a+rx "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR/.." "$BATS_TEST_TMPDIR/../.." "$SYSFS_ROOT" "$SYSFS_ROOT/block" "$SYSFS_ROOT/block/md0" "$SYSFS_MD"; chmod a+r "$MDSTAT"
  run su -p -s /bin/bash nobody -c "PATH='$PATH' scrub.sh"
  [ "$(cat "$SYSFS_MD/sync_action")" = idle ]
  [[ "$(notify_log)" == "NOTIFY|high|md0 scrub failed to start|"* ]]
}

@test "heartbeat flags attention on failed self-test" {
  log_is failed; heartbeat.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: weekly — ATTENTION|"*"read failure"* ]]
}
@test "heartbeat flags attention on hot drive" {
  log_is ok; cp "$FIXTURES/smart/attrs_57c.txt" "$FAKE_SMART_DIR/sdb.txt"; heartbeat.sh
  [[ "$(notify_log)" == "NOTIFY|high|Drive monitor: weekly — ATTENTION|"*"sdb 57°C"* ]]
}

@test "heartbeat shows non-zero bad-sector counts" {
  log_is ok; cp "$FIXTURES/smart/sectors_base.txt" "$FAKE_SMART_DIR/sdb.txt"; heartbeat.sh
  [[ "$(notify_log)" == *"sdb 41°C"*"reallocated 1"* ]]
}
@test "heartbeat omits bad-sector text when all zero" {
  log_is ok; heartbeat.sh
  [[ "$(cat "$STATE_DIR/notify.log")" != *"reallocated"* ]]
}
