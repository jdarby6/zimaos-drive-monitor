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
