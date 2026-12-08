load helpers
@test "week_of_month day 1 -> 1"  { DAY=1  run week_of_month.sh; [ "$output" = 1 ]; }
@test "week_of_month day 7 -> 1"  { DAY=7  run week_of_month.sh; [ "$output" = 1 ]; }
@test "week_of_month day 08 -> 2" { DAY=08 run week_of_month.sh; [ "$output" = 2 ]; }
@test "week_of_month day 14 -> 2" { DAY=14 run week_of_month.sh; [ "$output" = 2 ]; }
@test "week_of_month day 22 -> 4" { DAY=22 run week_of_month.sh; [ "$output" = 4 ]; }
@test "week_of_month day 28 -> 4" { DAY=28 run week_of_month.sh; [ "$output" = 4 ]; }
@test "week_of_month day 29 -> 5" { DAY=29 run week_of_month.sh; [ "$output" = 5 ]; }
@test "week_of_month default uses today" { run week_of_month.sh; [ "$status" -eq 0 ]; [[ "$output" =~ ^[1-5]$ ]]; }
