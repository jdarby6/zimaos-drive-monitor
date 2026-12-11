#!/usr/bin/env bash
# hc_ping.sh <exit_code>: dead-man switch. Tells a Healthchecks.io-style service
# (hosted or self-hosted) that md-watch is alive, by requesting
# $HEALTHCHECK_URL/<exit_code>. 0 = success; anything else marks the check failed.
# If the pings stop (server down, Docker stopped, internet down), the service
# alerts you from outside. Does nothing when HEALTHCHECK_URL is not set.
set -u
[ -n "${HEALTHCHECK_URL:-}" ] || exit 0
rc="${1:-1}"
url="${HEALTHCHECK_URL%/}/$rc"
if [ "${DRY_RUN:-0}" = 1 ]; then
  mkdir -p "$STATE_DIR"; echo "HC|$url" >> "$STATE_DIR/notify.log"; exit 0
fi
if ! curl -fsS --max-time 10 --retry 3 -o /dev/null "$url"; then
  echo "$(date "+%F %T") healthcheck ping failed (exit $rc); check internet access and HEALTHCHECK_URL"
  exit 1
fi
