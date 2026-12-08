#!/bin/sh
# Prints which week of the month today is (1-5): days 1-7 -> 1, 8-14 -> 2, ...
d="${DAY:-$(date +%d)}"; d="${d#0}"
echo $(( (d - 1) / 7 + 1 ))
