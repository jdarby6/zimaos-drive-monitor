load helpers

setup() {
  common_setup
  source "$ROOT/lib/mdstat.sh"
  export MD=md0
  export MDSTAT="$BATS_TEST_TMPDIR/mdstat"
  export SYSFS_ROOT="$BATS_TEST_TMPDIR/sys" SYSFS_MD="$BATS_TEST_TMPDIR/sys/block/md0/md"
  mkdir -p "$SYSFS_MD"; echo 0 > "$SYSFS_MD/mismatch_cnt"
}

use() { cp "$FIXTURES/mdstat/$1" "$MDSTAT"; }
state() { cat "$STATE_DIR/md0.state"; }

# --- md_state parsing ---
@test "md_state clean"      { run md_state "$FIXTURES/mdstat/clean" md0;      [ "$output" = clean ]; }
@test "md_state degraded"   { run md_state "$FIXTURES/mdstat/degraded" md0;   [ "$output" = degraded ]; }
@test "md_state recovering" { run md_state "$FIXTURES/mdstat/recovering" md0; [ "$output" = recovering:12.3 ]; }
@test "md_state resyncing"  { run md_state "$FIXTURES/mdstat/resyncing" md0;  [ "$output" = resyncing:40.0 ]; }
@test "md_state checking"   { run md_state "$FIXTURES/mdstat/checking" md0;   [ "$output" = checking:5.1 ]; }
@test "md_state inactive"   { run md_state "$FIXTURES/mdstat/inactive" md0;   [ "$output" = inactive ]; }
@test "md_state absent is missing" { run md_state "$FIXTURES/mdstat/absent" md0; [ "$output" = missing ]; }
@test "md_state unreadable file is missing" { run md_state /nonexistent md0; [ "$output" = missing ]; }

# --- transitions ---
@test "first run clean: no alert, state written" {
  use clean; run check_array.sh
  [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]; [ "$(state)" = clean ]
}

@test "first run degraded: urgent alert" {
  use degraded; run check_array.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|md0 DEGRADED|"*"[UUU_]"* ]]
}

@test "clean -> degraded alerts urgent" {
  use clean; check_array.sh; use degraded; run check_array.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|urgent|md0 DEGRADED|"* ]]
  [ "$(state)" = degraded ]
}

@test "degraded -> recovering alerts urgent rebuilding" {
  use degraded; check_array.sh; use recovering; check_array.sh
  [[ "$(notify_log | tail -1)" == "NOTIFY|urgent|md0 rebuilding|"*"12.3%"* ]]
}

@test "recovering progress change does not alert" {
  use recovering; check_array.sh; : > "$STATE_DIR/notify.log"
  use recovering40; run check_array.sh
  [ -z "$(notify_log)" ]
}

@test "recovering -> clean alerts healthy again" {
  use recovering; check_array.sh; use clean; check_array.sh
  [[ "$(notify_log | tail -1)" == "NOTIFY|default|md0 healthy again|"* ]]
}

@test "clean -> resyncing alerts high" {
  use clean; check_array.sh; use resyncing; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|high|md0 resync started|"* ]]
}

@test "clean -> checking alerts scrub started" {
  use clean; check_array.sh; use checking; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|default|md0 scrub started|"* ]]
}

@test "checking -> clean with mismatch 0 reports default" {
  use checking; check_array.sh; : > "$STATE_DIR/notify.log"
  use clean; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|default|md0 scrub finished|"*"mismatch_cnt=0"* ]]
}

@test "checking -> clean with mismatch 8 reports high" {
  use checking; check_array.sh; : > "$STATE_DIR/notify.log"
  echo 8 > "$SYSFS_MD/mismatch_cnt"; use clean; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|high|md0 scrub finished|"*"mismatch_cnt=8"* ]]
}

@test "absent array alerts urgent missing" {
  use clean; check_array.sh; use absent; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|md0 missing/inactive|"* ]]
}

@test "inactive array alerts urgent missing" {
  use clean; check_array.sh; use inactive; check_array.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|md0 missing/inactive|"* ]]
}

@test "failed notify keeps old state so alert retries" {
  use clean; check_array.sh; use degraded
  NOTIFY_FAIL=1 run check_array.sh
  [ "$status" -ne 0 ]; [ "$(state)" = clean ]
  run check_array.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|md0 DEGRADED|"* ]]
}

@test "degraded repeats only after 24h" {
  use clean; check_array.sh; use degraded; check_array.sh; check_array.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  touch -d '@1' "$STATE_DIR/rl.array.md0"; check_array.sh
  [ "$(notify_log | wc -l)" -eq 2 ]
  [[ "$(notify_log | tail -1)" == "NOTIFY|urgent|md0 STILL DEGRADED|"* ]]
}
@test "missing repeats after 24h" {
  use clean; check_array.sh; use absent; check_array.sh
  touch -d '@1' "$STATE_DIR/rl.array.md0"; check_array.sh
  [[ "$(notify_log | tail -1)" == "NOTIFY|urgent|md0 STILL missing/inactive|"* ]]
}
@test "clean state never repeats" {
  use clean; check_array.sh; touch -d '@1' "$STATE_DIR/rl.array.md0" 2>/dev/null || true; check_array.sh
  [ -z "$(notify_log)" ]
}
