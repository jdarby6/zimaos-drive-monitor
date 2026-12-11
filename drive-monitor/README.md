# Drive monitor

Sends alerts to your phone through [ntfy](https://ntfy.sh) when a drive or an mdadm RAID array needs attention. Made for ZimaOS, works on any Linux with Docker.

| Container | Job |
|---|---|
| `scrutiny` | Reads every drive's SMART health data every 6 h and keeps a history. It alerts when Scrutiny's failure model (based on Backblaze drive data) or the drive's own thresholds flag a problem. Dashboard: `http://<server-ip>:8090` |
| `md-watch` | Checks every md RAID array every 5 min and drive temperatures every 30 min. It also runs the self-test and scrub schedule and sends the weekly heartbeat. |

## Install / update

```bash
# copy this folder somewhere off the arrays, e.g. /DATA/drive-monitor (ZimaOS) or /opt/drive-monitor, then:
cd /DATA/drive-monitor
sudo bash install.sh
```

Any folder works, as long as its disk is **not** part of the arrays being monitored: the monitor has to keep running when the array is gone. On ZimaOS, `/DATA/drive-monitor` is on the internal storage and is always safe. `/DATA/AppData` is fine on some setups, but it can be a link onto the RAID array. To check a folder, run:

```bash
df -h "$(readlink -f /DATA/AppData)"   # "Filesystem" /dev/md… means it's on a RAID array
```

The installer does this check too, and prints a warning if its folder is on an md array (directly, or through LVM or encryption on top of one).

On ZimaOS/CasaOS the installer registers the stack as a dashboard tile (Drive Monitor, opening Scrutiny). Elsewhere it writes `docker-compose.local.yml` next to `install.sh` and starts the stack from that. It pulls the published `md-watch` image, or builds it locally if the pull fails (or with `BUILD_LOCAL=1`).

The first run creates `.env` with a private ntfy topic name and sends a test notification. In the ntfy app, tap **+** and subscribe to the topic `install.sh` printed. **Re-run `install.sh` after replacing, adding or removing a drive.** md-watch remembers every drive it has seen, so a drive that vanishes keeps raising "cannot read" until you re-run the installer.

The topic name is the only thing protecting your alerts, so keep `.env` private. See [SECURITY.md](../SECURITY.md).

## Settings (`.env`)

Edit `.env`, then re-run `sudo bash install.sh`.

| Setting | Default | Meaning |
|---|---|---|
| `NTFY_TOPIC` | random | Topic to subscribe to. Treat it like a password. |
| `NTFY_URL` | `https://ntfy.sh` | Your own ntfy server, if you run one. |
| `NTFY_TOKEN` | empty | ntfy access token, for servers or topics that need a login. |
| `DAILY_ALIVE` | `yes` | `no` stops the quiet daily "alive" push (the ATTENTION version, the Monday summary and all alerts still come). |
| `HEALTHCHECK_URL` | empty | Optional dead-man switch: a [Healthchecks.io](https://healthchecks.io) ping URL. See below. |
| `TZ` | from the host | Time zone for the schedule below. |
| `SCRUTINY_PORT` | `8090` | Dashboard port. |
| `MD` | `auto` | Arrays to watch: `auto` (every md array) or a list such as `md0 md1`. |
| `DISKS` | `auto` | Disks to watch: `auto` (every `sd*` disk, USB ones read with `-d sat`) or a list such as `sda:auto sdb:sat`. |
| `TEMP_MAX` | `55` | Temperature alert threshold, °C. |
| `HOST_NAME` | server's hostname | Name at the start of every alert. |

## Schedule (server local time)

| When | What |
|---|---|
| every 5 min | array state check, every array (alerts on changes only), then the dead-man ping if set |
| every 30 min | temperature check (alerts above `TEMP_MAX`, at most every 6 h per drive) |
| hourly (:15) | bad-sector counters (alerts only when a count goes **up**) |
| every 6 h | Scrutiny SMART collection (critical attributes only, no repeated alerts) |
| daily 12:00 | read self-test results, alert on failures |
| Sunday 03:00 | SMART self-test: **long** in the 2nd week of the month, **short** in other weeks |
| 4th Sunday 03:30 | scrub (`check`) of every clean, idle array |
| Tue–Sun 09:00 | daily "Drive monitor: alive" ping (low priority, no sound; off with `DAILY_ALIVE=no`) |
| Monday 09:00 | weekly check ("Drive monitor: weekly OK": arrays, temperatures, self-tests, bad sectors) |

## What each alert means

| Alert | Priority | What to do |
|---|---|---|
| **mdX DEGRADED** (repeats daily as "STILL DEGRADED") | urgent | A drive has dropped out of the array, and the array has no redundancy left. Find which drive failed (`cat /proc/mdstat`, Scrutiny) and replace it soon. Until then, avoid heavy use and make sure your backups are current. |
| **mdX rebuilding** | urgent | A rebuild onto a new drive is running. Leave the server alone until "healthy again" arrives. |
| **mdX missing/inactive** (repeats daily) | urgent | The array isn't running. With a USB enclosure this is usually it losing power or its USB connection. Check the cable and power, then reboot. **Never run `mdadm --create` to "fix" it.** |
| **cannot read sdX** | urgent | A drive stopped answering. Possible causes are a failing drive, a USB hiccup, or a cable problem. |
| **sdX self-test FAILED** | urgent | The drive found sectors it can't read. Plan to replace it now, while the other drives are still healthy. |
| **sdX: bad sectors increased** | high (reallocated) / urgent (pending, uncorrectable) | The drive is remapping or can't read sectors. One-off is common; a count that keeps climbing means replace it. Pending/uncorrectable going up is more serious: make sure backups are current. |
| **SMART warning** (from Scrutiny) | high | A health measurement is getting worse. Open the dashboard and watch whether it keeps climbing. If reallocated or pending sectors keep rising, replace the drive. |
| **sdX hot** | high | The drive is over `TEMP_MAX` (55 °C). Check the enclosure fan and the airflow around it. |
| **mdX resync started** | high | Usually follows an unclean shutdown. It should finish by itself. |
| **mdX scrub finished, mismatch_cnt=N** | default/high | `0` is perfect. Anything else means there are inconsistent blocks. Run another scrub, and if the count persists, look into it. |
| **mdX scrub failed to start** | high | md-watch could not start the monthly scrub. Check `md-watch/state/cron.log`. |
| **scrub skipped** | default | The array was busy or not healthy, so the scrub didn't run. The next one is a month later. |
| **Healthchecks: "down" or "failed"** (from Healthchecks, if set up) | your choice | md-watch stopped checking in, or a check couldn't send its alert. Check the server is up, then `docker ps` and `docker logs md-watch`. |
| **Drive monitor: alive** | low | Daily sign of life (array state, drives watched). **If a day passes without this or the Monday weekly check, the monitor itself is broken.** Check `docker ps`, `docker logs md-watch` and `md-watch/state/cron.log`. |
| **Drive monitor: weekly OK** | default | Monday's full check: all good. "ATTENTION" in the title means something needs a look. |

## After installing

```bash
sudo bash verify.sh   # live checks: sends a few test pushes and runs short self-tests (~4 min)
```

## Dead-man switch (optional, recommended)

Every alert comes from your server. If the server is off, Docker didn't start, the internet is down or md-watch has crashed, there are no alerts at all, and silence looks like "all is well". A dead-man switch alerts you **from outside** when md-watch stops checking in.

1. Create a free account at [healthchecks.io](https://healthchecks.io) (or run your own Healthchecks server).
2. Add a check. Set **Period** to 5 minutes and **Grace** to 30–60 minutes, so a reboot or a short outage doesn't alert.
3. Under **Integrations**, add how you want to be told: ntfy (another topic, or the same one), email, or many others. Email is a good second channel in case ntfy itself is the problem.
4. Copy the check's ping URL into `.env` as `HEALTHCHECK_URL=https://hc-ping.com/<uuid>` and re-run `install.sh`.

After each array check, md-watch requests `HEALTHCHECK_URL/<exit code>`. `0` means the check ran and any alert it needed was sent. Anything else (for example, the alert couldn't be sent) marks the check failed immediately. With this set, you can turn off the daily "alive" pushes with `DAILY_ALIVE=no`.

Keep the ping URL private: anyone who has it can send fake "all well" pings.

## Good to know

- **Hot-plugged drives:** the containers see the disks that existed when they started. After plugging in a new drive or creating a new array, re-run `install.sh` (or `docker restart md-watch scrutiny`). Until then, a new drive may show up as "cannot read".
- **Scrutiny's own alerts** are set to critical attributes only, without repeats. Some vendors (Seagate especially) encode attributes in ways Scrutiny's model reads as failing. md-watch's bad-sector check covers the attributes that matter and alerts whenever they go up.
- **Don't use ZimaOS's "update" button** for Drive Monitor; re-run `install.sh` instead.

## Handy commands

```bash
docker logs md-watch
tail -50 md-watch/state/cron.log                          # from the install folder
docker exec md-watch heartbeat.sh                          # send a summary now
docker exec md-watch start_selftest.sh short               # start short self-tests now
docker exec md-watch sh -c 'MDSTAT=/fixtures/mdstat/degraded STATE_DIR=/tmp check_array.sh'  # fake "degraded" alert
```

## Development

The tests run in Docker (`bats/bats`) against sample `/proc/mdstat` and `smartctl` output. Nothing touches real drives:

```bash
md-watch/run-tests.sh
```
