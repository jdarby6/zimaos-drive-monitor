#!/usr/bin/env bash
# Live checks after install. Run from the install folder: sudo bash verify.sh
# Sends real ntfy pushes (fake degraded/healthy, heartbeat, self-test notices,
# Scrutiny test). Never writes to the array; never starts a scrub.
set -u
cd "$(dirname "$0")"
PORT=$(sed -n 's/^SCRUTINY_PORT=//p' .env 2>/dev/null); PORT="${PORT:-8090}"
step() { printf '\n=== %s ===\n' "$*"; }

step "containers + restart policy"
docker ps --filter name=scrutiny --filter name=md-watch --format '{{.Names}}: {{.Status}}'
docker inspect -f '{{.Name}} restart={{.HostConfig.RestartPolicy.Name}}' md-watch scrutiny

step "md-watch startup log"
docker logs md-watch 2>&1 | tail -5

step "real array state (expect: clean, no alert)"
docker exec md-watch check_array.sh; echo "rc=$?"
for f in md-watch/state/md*.state; do echo "$(basename "$f" .state): $(cat "$f")"; done

step "drive temperatures as md-watch sees them"
docker exec md-watch bash -c '. /app/lib/smart.sh; for d in $(disks_list); do printf "%s -> %s°C\n" "$d" "$(smart_temp "${d%%:*}" "${d#*:}" || echo UNREADABLE)"; done'

step "scrub control: sync_action readable + writable (writes 'idle' only if already idle)"
docker exec md-watch bash -c '. /app/lib/mdstat.sh; for md in $(md_list /proc/mdstat); do f=$(md_sysfs $md)/sync_action; a=$(cat $f); printf "%s sync_action=%s " $md "$a"; if [ "$a" = idle ]; then echo idle > $f && echo "write: OK"; else echo "write: skipped (busy)"; fi; done'

step "fake DEGRADED then healthy (sample data, separate state dir) -> 2 pushes"
docker exec md-watch sh -c 'rm -rf /tmp/fake; MDSTAT=/fixtures/mdstat/clean STATE_DIR=/tmp/fake check_array.sh; MDSTAT=/fixtures/mdstat/degraded STATE_DIR=/tmp/fake check_array.sh; echo "degraded rc=$?"; sleep 5; MDSTAT=/fixtures/mdstat/clean STATE_DIR=/tmp/fake check_array.sh; echo "healthy rc=$?"; rm -rf /tmp/fake'

step "heartbeat -> 1 push"
docker exec md-watch heartbeat.sh; echo "rc=$?"

step "Scrutiny: collect now + device count"
docker exec scrutiny scrutiny-collector-metrics run >/tmp/scrutiny-collect.log 2>&1; echo "collector rc=$?"; tail -3 /tmp/scrutiny-collect.log
curl -s "http://localhost:$PORT/api/summary" | grep -o '"device_name":"[a-z]*"' | sort
step "Scrutiny test notification -> 1 push"
curl -s -X POST "http://localhost:$PORT/api/health/notify"; echo

step "SMART short self-tests -> 1 push, results in ~3 min"
docker exec md-watch start_selftest.sh short; echo "rc=$?"
sleep 180
docker exec md-watch check_selftests.sh; echo "check rc=$?"
docker exec md-watch bash -c '. /app/lib/smart.sh; for d in $(disks_list); do printf "%s: %s\n" "${d%%:*}" "$(selftest_top "${d%%:*}" "${d#*:}")"; done'

step "cron log"
tail -5 md-watch/state/cron.log 2>/dev/null || echo "(empty so far)"
echo; echo "VERIFY DONE"
