load helpers

setup() {
  common_setup
  source "$ROOT/lib/smart.sh"
  export FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"; mkdir -p "$FAKE_SMART_DIR"
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl" DISKS="sdb:sat"
}
attrs() { cp "$FIXTURES/smart/$1.txt" "$FAKE_SMART_DIR/${2:-sdb}.txt"; }

@test "smart_attr_raw reads first raw number" {
  run smart_attr_raw "$(cat "$FIXTURES/smart/sectors_base.txt")" 5; [ "$output" = 1 ]
  run smart_attr_raw "$(cat "$FIXTURES/smart/sectors_base.txt")" 188; [ "$output" = 0 ]
  run smart_attr_raw "$(cat "$FIXTURES/smart/attrs_ssd_29c.txt")" 197; [ -z "$output" ]
}
@test "first run records baseline silently" {
  attrs sectors_base; run check_sectors.sh
  [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]
  [ "$(cat "$STATE_DIR/sectors.sdb")" = "5=1 187=0 197=0 198=0" ]
}
@test "unchanged counts: no alert" {
  attrs sectors_base; check_sectors.sh; run check_sectors.sh; [ -z "$(notify_log)" ]
}
@test "reallocated increase alerts high once" {
  attrs sectors_base; check_sectors.sh; attrs sectors_realloc2; check_sectors.sh; check_sectors.sh
  [ "$(notify_log | wc -l)" -eq 1 ]
  [[ "$(notify_log)" == "NOTIFY|high|sdb: bad sectors increased|"*"reallocated 1 → 2"* ]]
}
@test "pending increase alerts urgent" {
  attrs sectors_base; check_sectors.sh; attrs sectors_pending8; check_sectors.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb: bad sectors increased|"*"pending 0 → 8"* ]]
}
@test "uncorrectable increases alert urgent listing each" {
  attrs sectors_base; check_sectors.sh; attrs sectors_uncorrect; check_sectors.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb: bad sectors increased|"*"reported-uncorrectable 0 → 3"*"offline-uncorrectable 0 → 2"* ]]
}
@test "decrease updates baseline silently, next increase alerts" {
  attrs sectors_pending8; check_sectors.sh; attrs sectors_base; check_sectors.sh
  [ -z "$(notify_log)" ]; [ "$(cat "$STATE_DIR/sectors.sdb")" = "5=1 187=0 197=0 198=0" ]
  attrs sectors_pending8; check_sectors.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|sdb: bad sectors increased|"* ]]
}
@test "failed notify keeps old baseline so alert retries" {
  attrs sectors_base; check_sectors.sh; attrs sectors_realloc2
  NOTIFY_FAIL=1 run check_sectors.sh; [ "$status" -ne 0 ]
  [ "$(cat "$STATE_DIR/sectors.sdb")" = "5=1 187=0 197=0 198=0" ]
  check_sectors.sh; [[ "$(notify_log)" == "NOTIFY|high|sdb: bad sectors increased|"* ]]
}
@test "unreadable drive is skipped without error" {
  run check_sectors.sh; [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]
}
@test "drive without these attributes (SSD) is fine" {
  attrs attrs_ssd_29c; check_sectors.sh; run check_sectors.sh
  [ "$status" -eq 0 ]; [ -z "$(notify_log)" ]
}
