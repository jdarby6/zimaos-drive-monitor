# Shared bats setup: never send real notifications, isolated state per test.
bats_require_minimum_version 1.5.0
ROOT="$BATS_TEST_DIRNAME/.."
FIXTURES="$BATS_TEST_DIRNAME/fixtures"
PATH="$ROOT/bin:$PATH"

common_setup() {
  export DRY_RUN=1
  export STATE_DIR="$BATS_TEST_TMPDIR/state"
  mkdir -p "$STATE_DIR"
  export LIB_DIR="$ROOT/lib"
  unset NOTIFY_FAIL NTFY_TOPIC
}

notify_log() { cat "$STATE_DIR/notify.log" 2>/dev/null; }
