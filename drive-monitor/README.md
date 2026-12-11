# Drive monitor (ZimaOS)

Sends alerts to your phone through [ntfy](https://ntfy.sh) when a drive or the RAID array needs attention.

| Container | Job |
|---|---|
| `scrutiny` | Reads every drive's SMART health data every 6 h and keeps a history. It alerts when Scrutiny's failure model (based on Backblaze drive data) or the drive's own thresholds flag a problem. Dashboard: `http://<zima-ip>:8090` |
| `md-watch` | Checks the RAID array every 5 min and drive temperatures every 30 min. It also runs the self-test and scrub schedule and sends the weekly heartbeat. |

## Install / update

```bash
# copy this folder to /DATA/drive-monitor, then:
cd /DATA/drive-monitor
sudo bash install.sh
```

Install it to `/DATA/drive-monitor`, on the internal SSD. **Don't use `/DATA/AppData`.** On ZimaOS that folder can be a link onto the RAID array, and the monitor has to keep running when the array is gone.

The first run creates `.env` with a private ntfy topic name and sends a test notification. In the ntfy app, tap **+** and subscribe to the topic `install.sh` printed. **Re-run `install.sh` after replacing, adding or removing a drive.** md-watch remembers every drive it has seen, so a drive that vanishes keeps raising "cannot read" until you re-run the installer.

The topic name is the only thing protecting your alerts, so keep `.env` private.

## Schedule (server local time)

| When | What |
|---|---|
| every 5 min | array state check (alerts on changes only) |
| every 30 min | temperature check (alerts above 55 °C, at most every 6 h per drive) |
| hourly (:15) | bad-sector counters (alerts only when a count goes **up**) |
| every 6 h | Scrutiny SMART collection (critical attributes only, no repeated alerts) |
| daily 12:00 | read self-test results, alert on failures |
| Sunday 03:00 | SMART self-test: **long** in the 2nd week of the month, **short** in other weeks |
| 4th Sunday 03:30 | array scrub (`check`) |
| Tue–Sun 09:00 | daily "Drive monitor: alive" ping (low priority, no sound) |
| Monday 09:00 | weekly check ("Drive monitor: weekly OK": array, temperatures, self-tests, bad sectors) |

## What each alert means

| Alert | Priority | What to do |
|---|---|---|
| **md0 DEGRADED** (repeats daily as "STILL DEGRADED") | urgent | A drive has dropped out of the array, and the array has no redundancy left. Find which drive failed (`cat /proc/mdstat`, Scrutiny) and replace it soon. Until then, avoid heavy use and make sure your backups are current. |
| **md0 rebuilding** | urgent | A rebuild onto a new drive is running. Leave the server alone until "healthy again" arrives. |
| **md0 missing/inactive** (repeats daily) | urgent | The array isn't running. This is usually the DAS losing power or its USB connection. Check the cable and power, then reboot. **Never run `mdadm --create` to "fix" it.** |
| **cannot read sdX** | urgent | A drive stopped answering. Possible causes are a failing drive, a USB hiccup, or a cable problem. |
| **sdX self-test FAILED** | urgent | The drive found sectors it can't read. Plan to replace it now, while the other three are still healthy. |
| **sdX: bad sectors increased** | high (reallocated) / urgent (pending, uncorrectable) | The drive is remapping or can't read sectors. One-off is common; a count that keeps climbing means replace it. Pending/uncorrectable going up is more serious: make sure backups are current. |
| **SMART warning** (from Scrutiny) | high | A health measurement is getting worse. Open the dashboard and watch whether it keeps climbing. If reallocated or pending sectors keep rising, replace the drive. |
| **sdX hot** | high | The drive is over 55 °C. Check the DAS fan and the airflow around it. |
| **md0 resync started** | high | Usually follows an unclean shutdown. It should finish by itself. |
| **md0 scrub finished, mismatch_cnt=N** | default/high | `0` is perfect. Anything else means there are inconsistent blocks. Run another scrub, and if the count persists, look into it. |
| **md0 scrub failed to start** | high | md-watch could not start the monthly scrub. Check `md-watch/state/cron.log`. |
| **scrub skipped** | default | The array was busy or not healthy, so the scrub didn't run. The next one is a month later. |
| **Drive monitor: alive** | low | Daily sign of life (array state, drives watched). **If a day passes without this or the Monday weekly check, the monitor itself is broken.** Check `docker ps` and `md-watch/state/cron.log`. |
| **Drive monitor: weekly OK** | default | Monday's full check: all good. "ATTENTION" in the title means something needs a look. |

## After installing

```bash
sudo bash verify.sh   # live checks: sends a few test pushes and runs short self-tests (~4 min)
```

## Handy commands

```bash
docker logs md-watch
tail -50 /DATA/drive-monitor/md-watch/state/cron.log
docker exec md-watch heartbeat.sh                          # send a summary now
docker exec md-watch start_selftest.sh short               # start short self-tests now
docker exec md-watch sh -c 'MDSTAT=/fixtures/mdstat/degraded STATE_DIR=/tmp check_array.sh'  # fake "degraded" alert
```

## Development

The tests run in Docker (`bats/bats`) against sample `/proc/mdstat` and `smartctl` output. Nothing touches real drives:

```bash
md-watch/run-tests.sh
```
