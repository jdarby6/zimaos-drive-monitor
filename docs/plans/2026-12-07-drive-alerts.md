# Drive & RAID Alerting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Send ntfy alerts for drive health, RAID degradation, temperature and failed self-tests on the user's ZimaOS server. Also run scheduled self-tests and scrubs, and send a weekly heartbeat.

**Architecture:** One compose project in `/DATA/AppData/drive-monitor/` with two containers:
- **Scrutiny (omnibus):** SMART history, dashboard and SMART alerts.
- **`md-watch`:** a small Alpine container running bash scripts from cron. It watches `/proc/mdstat`, temperatures and self-test logs, kicks off tests and scrubs, and sends the heartbeat.

The scripts read every external input (mdstat path, sysfs dir, smartctl binary, ntfy URL) from env vars. That lets the tests run them against fixtures, without root, on a Mac.

**Tech Stack:** bash, smartmontools, curl, busybox crond (Alpine 3.20), bats-core for tests, Docker Compose, Scrutiny `ghcr.io/analogj/scrutiny:master-omnibus`, ntfy.sh.

**Spec:** `docs/2026-12-07-drive-alerts-design.md`

## Global Constraints

- Disks: `sda` (boot SSD, smartctl type `auto`); `sdb sdc sdd sde` (USB DAS, type `sat`). Array: `md0`.
- Notifications go to `https://ntfy.sh/<topic>`. The topic is `zima-disks-` plus 32 random hex chars, generated once and stored only in `.env` (`NTFY_TOPIC`).
- Priorities:
  - `urgent`: degraded or missing array, failed self-test, unreadable drive
  - `high`: resync, temperature, SMART warnings (Scrutiny)
  - `default`: check or scrub results, recovered, heartbeat
- Temperature alert above `55` °C, at most once per 6 h per drive.
- The array check runs every 5 min. Alerts fire on state **kind** change only; progress % changes never alert.
- Schedules (server local time):
  - Short self-test: every Sunday 03:00, except the 2nd Sunday.
  - Long self-test: 2nd Sunday 03:00.
  - Scrub (`check`): 4th Sunday 03:00.
  - Self-test log check: daily 12:00.
  - Heartbeat: Monday 09:00.
  - Temperature check: every 30 min.
  - Scrutiny collector: every 6 h.
- All persistent state lives under `/DATA/AppData/drive-monitor/` and nothing is written to ZimaOS system paths.
- Nothing writes to the array except `echo check > /sys/block/md0/md/sync_action`.
- Testing never fails, removes or re-adds a real drive.
- The workspace is not a git repo, so the commit steps are omitted.

## Review Focus

1. **DAS unplugged or USB drop:** `md0` is absent from mdstat or shows `inactive`. Expected: an urgent alert "md0 missing/inactive", not silence. *(Task 2: `md_state` returns `missing`/`inactive`, and the check_array test covers it.)*
2. **smartctl can't read a drive** (drive vanished from the bus). Expected: an urgent "cannot read sdX" alert, rate-limited the same way as temperature alerts. *(Task 3 test.)*
3. **First run with no state file.** Expected: silence when the array is clean, and an alert when it isn't. *(Task 2 test.)*
4. **ntfy is unreachable** (internet down). Expected: the state file isn't updated, so the alert is retried on the next run. *(Task 2 test: `notify` returns non-zero, and the state stays the same.)*
5. **A scrub comes due while a resync or recovery is running.** Expected: the scrub is skipped with a default-priority notice and doesn't interrupt the rebuild. *(Task 4 test.)*

---

### Task 1: Notification helper and test harness

**Files:**
- Create: `drive-monitor/md-watch/lib/notify.sh`
- Create: `drive-monitor/md-watch/tests/notify.bats`
- Create: `drive-monitor/md-watch/tests/helpers.bash` (sets `DRY_RUN=1`, a temp `STATE_DIR`, and `FIXTURES=tests/fixtures`)

**Interfaces:**
- Produces: `notify <priority> <title> <message> [tags]`, which returns curl's exit status.
  - It posts to `$NTFY_URL/$NTFY_TOPIC` (`NTFY_URL` defaults to `https://ntfy.sh`) with `Priority`, `Title` and `Tags` headers.
  - When `DRY_RUN=1`, it appends `NOTIFY|<priority>|<title>|<message>` to `$STATE_DIR/notify.log` instead and returns 0.
  - When `NOTIFY_FAIL=1` (test-only), it returns 1.

- [ ] **Step 1:** Install bats (`brew install bats-core`). Check: `bats --version` prints `Bats 1.x`.
- [ ] **Step 2: Write the failing tests.** Add `notify writes dry-run line`, which asserts that the log equals `NOTIFY|urgent|md0 degraded|msg`. Add `notify fails without topic outside dry-run`, which asserts status ≠ 0 with an error on stderr.
- [ ] **Step 3:** Run `bats drive-monitor/md-watch/tests/notify.bats`. Expected: FAIL (file not found).
- [ ] **Step 4:** Implement `notify.sh`, using `curl -fsS --max-time 15`.
- [ ] **Step 5:** Run the tests. Expected: PASS.

### Task 2: Array state parsing and change alerts

**Files:**
- Create: `drive-monitor/md-watch/lib/mdstat.sh`
- Create: `drive-monitor/md-watch/bin/check_array.sh`
- Create fixtures in `tests/fixtures/mdstat/`: `clean`, `degraded`, `recovering`, `resyncing`, `checking`, `inactive`, `absent`. Write them in real mdstat format for a 4-disk RAID 5, using `[4/4] [UUUU]`, `[4/3] [UUU_]`, and lines such as `recovery = 12.3%`, `resync = 40.0%` and `check = 5.1%`.
- Create: `tests/check_array.bats`

**Interfaces:**
- Consumes: `notify` (Task 1).
- Produces: `md_state <mdstat_file> <md_name>`. It prints exactly one of: `clean`, `degraded`, `recovering:<pct>`, `resyncing:<pct>`, `checking:<pct>`, `inactive`, `missing`.
  - Precedence when both appear: recovery/resync/check line > `_` in the member map.
- Produces: `check_array.sh`, with env `MDSTAT` (default `/proc/mdstat`), `MD` (default `md0`), `SYSFS_MD` (default `/sys/block/$MD/md`) and `STATE_DIR`. It keeps `$STATE_DIR/$MD.state`, which holds only the kind (the text before `:`).

Alert rules (kind transitions):

| From → To | Priority | Title |
|---|---|---|
| anything → `degraded` | urgent | `md0 DEGRADED` (includes the member map, e.g. `[UUU_]`) |
| anything → `recovering` | urgent | `md0 rebuilding` |
| anything → `missing`/`inactive` | urgent | `md0 missing/inactive` |
| anything → `resyncing` | high | `md0 resync started` |
| anything → `checking` | default | `md0 scrub started` |
| `checking` → `clean` | default | `md0 scrub finished`, with `mismatch_cnt=<n>` read from `$SYSFS_MD/mismatch_cnt`; **high** if n>0 |
| other → `clean` | default | `md0 healthy again` |
| no state file, now `clean` | — | no alert; write the state |

- [ ] **Step 1: Write the failing tests.**
  - `md_state` for each fixture: assert the exact output, for example `recovering:12.3` and `missing` for `absent`.
  - check_array transitions:
    - clean→degraded alerts urgent.
    - degraded→recovering alerts urgent.
    - recovering 12%→recovering 40% sends no alert.
    - checking→clean with `mismatch_cnt` 0 sends a default alert containing `mismatch_cnt=0`; with 8 it sends a high alert.
    - The first run clean sends nothing, and the first run degraded alerts.
    - `absent` alerts urgent.
    - With `NOTIFY_FAIL=1`, a degraded run exits non-zero and the state file is unchanged.
- [ ] **Step 2:** Run `bats tests/check_array.bats`. Expected: FAIL.
- [ ] **Step 3:** Implement `mdstat.sh` and `check_array.sh`. Write the new state only after `notify` succeeds.
- [ ] **Step 4:** Run the tests. Expected: all PASS.

### Task 3: Drive temperature and readability check

**Files:**
- Create: `drive-monitor/md-watch/lib/smart.sh`
- Create: `drive-monitor/md-watch/bin/check_temps.sh`
- Create fixtures:
  - `tests/fixtures/smart/attrs_48c.txt`: copy the `smartctl -A` output for `sdb` from the user's paste, where attribute 194 has raw `48 (0 20 0 0 0)`.
  - `attrs_57c.txt`
  - `attrs_ssd_29c.txt`: from the `sda` paste, where 194 has raw `29 (Min/Max 25/33)`.
- Create: `tests/fake_smartctl`, a script that prints `$FAKE_SMART_DIR/<dev>.txt` or exits 2 when that file is missing.
- Create: `tests/check_temps.bats`

**Interfaces:**
- Produces: `DISKS` env var format: `"sda:auto sdb:sat sdc:sat sdd:sat sde:sat"`. Compose sets this.
- Produces: `smart_temp <dev> <type>`. It prints an integer °C, taken from the first number of the attribute 194 raw value (falling back to 190), and returns 1 if it can't read the drive. It calls `${SMARTCTL:-smartctl} -A -d <type> /dev/<dev>`.
- Produces: `rate_limited <key> <seconds>`, which returns 0 when `$STATE_DIR/rl.<key>` is newer than `<seconds>`, and otherwise touches the file and returns 1.
- `check_temps.sh` uses `TEMP_MAX` (default 55):
  - It sends a high `sdX hot: 57°C` alert, rate-limited under `temp.sdX` for 21600 s.
  - It sends an urgent `cannot read sdX` alert, rate-limited under `read.sdX` for 21600 s.

- [ ] **Step 1: Write the failing tests.**
  - `smart_temp` gives 48 for the HDD fixture and 29 for the SSD fixture.
  - 57 °C alerts once, and a second run within the window sends nothing.
  - 48 °C sends nothing.
  - A missing fixture sends an urgent alert naming the device.
- [ ] **Step 2:** Run the tests. Expected: FAIL.
- [ ] **Step 3:** Implement `smart.sh` and `check_temps.sh`.
- [ ] **Step 4:** Run the tests. Expected: PASS.

### Task 4: Self-tests, scrub and heartbeat

**Files:**
- Create: `drive-monitor/md-watch/bin/start_selftest.sh`
- Create: `drive-monitor/md-watch/bin/check_selftests.sh`
- Create: `drive-monitor/md-watch/bin/scrub.sh`
- Create: `drive-monitor/md-watch/bin/heartbeat.sh`
- Create fixtures:
  - `tests/fixtures/smart/selftest_ok.txt`
  - `selftest_failed.txt`: the top entry is `Extended offline    Completed: read failure    90%   3500   123456`
  - `selftest_running.txt`
  - `selftest_none.txt`: "No self-tests have been logged."
- Create: `tests/maintenance.bats`

**Interfaces:**
- Consumes: `notify`, `md_state`, `smart_temp`, `DISKS`, `SMARTCTL`.
- `start_selftest.sh short|long`:
  - Runs `smartctl -t <kind> -d <type> /dev/<dev>` for every disk in `DISKS`.
  - Sends one default notice listing the drives it started, plus an urgent alert for any drive where it failed.
- `check_selftests.sh`:
  - Reads `smartctl -l selftest` and looks only at the top entry.
  - Alerts urgent when the status is not `Completed without error` and not `in progress`, and the entry's LifeTime hours ≠ `$STATE_DIR/selftest.<dev>`. It then records those hours, so each failure alerts once.
- `scrub.sh`:
  - When `$SYSFS_MD/sync_action` reads `idle`, it writes `check` to it.
  - Otherwise it sends a default `scrub skipped: md0 busy (<action>)` notice and writes nothing.
  - check_array sends the start and finish messages.
- `heartbeat.sh`: sends one default message with the title `Drive monitor: weekly OK`. The body contains:
  - the `md_state` result
  - `<dev> <temp>°C` for each disk
  - the top self-test status for each disk

  If the array isn't clean, the title becomes `Drive monitor: weekly — ATTENTION` at high priority.

- [ ] **Step 1: Write the failing tests.**
  - A failed self-test alerts urgent once, and running it again sends nothing.
  - Running and none send nothing.
  - Scrub when idle writes `check` into a temp `sync_action` file.
  - Scrub when `recover` writes nothing and sends the skipped notice.
  - The heartbeat body contains `md0: clean`, `sdb 48°C` and `Completed without error`.
- [ ] **Step 2:** Run the tests. Expected: FAIL.
- [ ] **Step 3:** Implement the four scripts.
- [ ] **Step 4:** Run `bats drive-monitor/md-watch/tests/`. Expected: all PASS.

### Task 5: Container, cron and compose

**Files:**
- Create: `drive-monitor/md-watch/Dockerfile`: `alpine:3.20`, `apk add bash curl smartmontools tzdata`. It copies `lib/`, `bin/` and `crontab`, and runs `crond -f -l 8`.
- Create: `drive-monitor/md-watch/crontab`, with:
  - `*/5 * * * *` check_array
  - `*/30 * * * *` check_temps
  - `0 12 * * *` check_selftests
  - `0 3 * * 0 [ $(date +\%d) -lt 8 ] || [ $(date +\%d) -gt 14 ] && start_selftest.sh short`
  - `0 3 8-14 * * [ $(date +\%u) = 7 ] && start_selftest.sh long`
  - `0 3 22-28 * * [ $(date +\%u) = 7 ] && scrub.sh`
  - `0 9 * * 1` heartbeat

  Every job's output goes to `/state/cron.log`. The env comes from the container env: the entrypoint dumps env to `/etc/profile.d/env.sh`, and each job sources it.
- Create: `drive-monitor/scrutiny/collector.yaml`: devices `/dev/sda` type `auto`, and `/dev/sdb` to `/dev/sde` type `sat`.
- Create: `drive-monitor/scrutiny/scrutiny.yaml`: `notify.urls: ["ntfy://ntfy.sh/${NTFY_TOPIC}"]`, with the topic substituted by `install.sh`.
- Create: `drive-monitor/docker-compose.yml`
  - `scrutiny`:
    - `cap_add: [SYS_RAWIO, SYS_ADMIN]`
    - devices `sda` to `sde`
    - `/run/udev:/run/udev:ro`
    - `./scrutiny:/opt/scrutiny/config`
    - `./scrutiny/influxdb:/opt/scrutiny/influxdb`
    - `COLLECTOR_CRON_SCHEDULE="0 */6 * * *"`
    - port `8090:8080`
    - `restart: unless-stopped`
  - `md-watch`:
    - `privileged: true`
    - `/sys/block/md0/md:/sys/block/md0/md`
    - `./md-watch/state:/state`
    - `env_file: .env`
    - `DISKS`, `STATE_DIR=/state`, `TZ`
    - `restart: unless-stopped`

    `/proc/mdstat` isn't namespaced, so the container reads the host's copy.
- Create: `drive-monitor/install.sh`:
  - Generates `.env` with `NTFY_TOPIC=zima-disks-$(openssl rand -hex 16)` when it doesn't already exist.
  - Renders `scrutiny.yaml`.
  - Runs `docker compose up -d --build`.
  - Sends a `Drive monitor installed` test notification.
  - Prints the ntfy subscribe URL.
- Create: `drive-monitor/README.md`: what alerts mean and what to do for each, how to subscribe in the ntfy app, and how to check that it's alive.

- [ ] **Step 1:** If Docker is available locally, run `docker build drive-monitor/md-watch`. Expected: it succeeds. Then run `docker run --rm -e DRY_RUN=1 -e STATE_DIR=/tmp -e MDSTAT=/fixtures/degraded -v $PWD/drive-monitor/md-watch/tests/fixtures/mdstat:/fixtures <img> check_array.sh && cat /tmp/notify.log`. Expected: it shows `NOTIFY|urgent|md0 DEGRADED`. If Docker isn't available, defer this to Task 6.
- [ ] **Step 2:** Run `docker compose -f drive-monitor/docker-compose.yml config`. Expected: valid output, no errors.

### Task 6: Deploy to ZimaOS and verify live

Settle with the user how the files get there: SSH from this machine (they give the host or user, and they type any password themselves), or they `scp` the folder.

- [ ] **Step 1:** Copy `drive-monitor/` to `/DATA/AppData/drive-monitor/` and run `sudo bash install.sh`. Expected: both containers are `Up` (`docker ps`), and the user receives the "installed" push on their phone after subscribing to the printed topic.
- [ ] **Step 2:** Run `docker exec md-watch check_array.sh; cat /DATA/AppData/drive-monitor/md-watch/state/md0.state`. Expected: `clean`, with no alert.
- [ ] **Step 3:** Run a fake degraded state live: `docker exec -e MDSTAT=/tmp/x md-watch sh -c 'cp /fixtures/degraded /tmp/x; check_array.sh'`. Copy the fixtures into the image under `/fixtures`. Expected: an urgent push arrives. Then run plain `check_array.sh`. Expected: a `healthy again` push.
- [ ] **Step 4:** Run `docker exec md-watch heartbeat.sh`. Expected: a push listing `md0: clean` and the 5 drive temperatures.
- [ ] **Step 5:** Run `docker exec md-watch start_selftest.sh short`, wait 2 min, then run `check_selftests.sh`. Expected: a "started" notice and no failure alerts.
- [ ] **Step 6:** Open `http://<zima-ip>:8090` and run `docker exec scrutiny scrutiny-collector-metrics run`. Expected: 5 drives listed with SMART data. In Scrutiny Settings, set Device Status threshold to **Both** and Notify on **Warn**, and use its "Send test notification". Expected: a push arrives.
- [ ] **Step 7:** Reboot-proofing: `docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' md-watch scrutiny`. Expected: `unless-stopped` for both.
