load helpers

setup() { common_setup; source "$ROOT/lib/notify.sh"; }

@test "notify writes dry-run line" {
  run notify urgent "md0 degraded" "msg"
  [ "$status" -eq 0 ]
  [ "$(notify_log)" = "NOTIFY|urgent|md0 degraded|msg" ]
}

@test "notify fails without topic outside dry-run" {
  DRY_RUN=0
  run --separate-stderr notify urgent "t" "m"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *NTFY_TOPIC* ]]
}

@test "notify returns failure when NOTIFY_FAIL=1" {
  NOTIFY_FAIL=1 run notify urgent "t" "m"
  [ "$status" -ne 0 ]
  [ -z "$(notify_log)" ]
}

fake_curl() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nfor a; do echo "$a"; done > "%s/curl.args"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/curl"
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"; PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "notify posts to custom server with bearer token" {
  fake_curl; DRY_RUN=0 NTFY_TOPIC=t NTFY_URL=https://ntfy.example.org NTFY_TOKEN=tk_abc notify high "T" "m"
  grep -qx "Authorization: Bearer tk_abc" "$BATS_TEST_TMPDIR/curl.args"
  grep -qx "https://ntfy.example.org/t" "$BATS_TEST_TMPDIR/curl.args"
  grep -qx "Priority: high" "$BATS_TEST_TMPDIR/curl.args"
}
@test "notify sends no auth header without a token" {
  fake_curl; DRY_RUN=0 NTFY_TOPIC=t notify default "T" "m"
  ! grep -q "Authorization" "$BATS_TEST_TMPDIR/curl.args"
  grep -qx "https://ntfy.sh/t" "$BATS_TEST_TMPDIR/curl.args"
}
