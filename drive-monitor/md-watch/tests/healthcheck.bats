load helpers

setup() {
  common_setup
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nfor a; do echo "$a"; done > "%s/curl.args"\nexit ${FAKE_CURL_RC:-0}\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/curl"
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"; PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  unset HEALTHCHECK_URL
}
curl_args() { cat "$BATS_TEST_TMPDIR/curl.args" 2>/dev/null; }

@test "no HEALTHCHECK_URL: does nothing" {
  DRY_RUN=0 run hc_ping.sh 0
  [ "$status" -eq 0 ]; [ -z "$output" ]
  [ ! -e "$BATS_TEST_TMPDIR/curl.args" ]
}
@test "success pings URL/0" {
  DRY_RUN=0 HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh 0
  [ "$status" -eq 0 ]
  curl_args | grep -qx "https://hc-ping.com/abc/0"
}
@test "failure pings URL/<exit code>" {
  DRY_RUN=0 HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh 2
  curl_args | grep -qx "https://hc-ping.com/abc/2"
}
@test "trailing slash in URL is handled" {
  DRY_RUN=0 HEALTHCHECK_URL=https://hc.example.org/ping/abc/ run hc_ping.sh 0
  curl_args | grep -qx "https://hc.example.org/ping/abc/0"
}
@test "missing exit code counts as failure" {
  DRY_RUN=0 HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh
  curl_args | grep -qx "https://hc-ping.com/abc/1"
}
@test "ping retries and times out" {
  DRY_RUN=0 HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh 0
  curl_args | grep -qx -- "--retry"; curl_args | grep -qx -- "--max-time"
}
@test "unreachable service is reported, not silent" {
  DRY_RUN=0 FAKE_CURL_RC=7 HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh 0
  [ "$status" -ne 0 ]; [[ "$output" == *"healthcheck ping failed"* ]]
}
@test "dry run logs instead of sending" {
  HEALTHCHECK_URL=https://hc-ping.com/abc run hc_ping.sh 0
  [ ! -e "$BATS_TEST_TMPDIR/curl.args" ]
  [ "$(notify_log)" = "HC|https://hc-ping.com/abc/0" ]
}
@test "crontab pings after the array check with its exit code" {
  grep -E '^\*/5 .*check_array\.sh.*; hc_ping\.sh \$\?' "$ROOT/crontab"
}
