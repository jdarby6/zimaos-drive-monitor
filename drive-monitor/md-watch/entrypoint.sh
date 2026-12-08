#!/bin/sh
# busybox crond starts jobs with an empty environment: snapshot ours for them.
mkdir -p /state
export -p > /app/env.sh
echo "md-watch started; disks: $(bash -c '. /app/lib/smart.sh; disks_list')"
exec crond -f -l 8
