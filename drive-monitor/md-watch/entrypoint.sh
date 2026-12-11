#!/bin/sh
# busybox crond starts jobs with an empty environment: snapshot ours for them.
mkdir -p /state
export -p > /app/env.sh
echo "md-watch started; disks: $(bash -c '. /app/lib/smart.sh; disks_list')"
# "monitor is back" push (retries while the network comes up after a reboot)
startup_notify.sh >> /state/cron.log 2>&1 &
exec crond -f -d 8   # log to stderr, so errors show in `docker logs md-watch`
