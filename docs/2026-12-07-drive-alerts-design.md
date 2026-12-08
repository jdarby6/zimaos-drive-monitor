# Drive & RAID Alerting for ZimaOS — Design

## Why
A failing drive in the RAID 5 array went unnoticed until a resync surfaced it, and recovery took weeks. The goal is to hear about a drive going bad early enough to replace it calmly while the other three are healthy.

## Setup (as found)
- ZimaOS, kernel 6.18, smartctl 7.5 available on the host.
- ORICO 5-bay USB DAS. Four Seagate Exos 4 TB (ST4000NM0035) drives, `sdb`–`sde`, in mdadm RAID 5 `md0` (10.9 TB).
- Boot SSD `sda` (LITEON 256 GB), internal SATA.
- SMART passes through the USB bridge with `-d sat`. The overall pass/fail flag does **not** pass through, so health must be judged from attributes.
- `sdb` runs 48 °C (52 °C max). It has 1 UDMA CRC error and has never run a self-test.

## Goals
1. **Early warning:** a drive's health attributes start degrading (reallocated or pending sectors, uncorrectables, CRC errors growing, failed self-test).
2. **Urgent alert:** `md0` goes degraded, or starts a rebuild or resync. Another alert fires when it recovers.
3. **Prevention:** routine self-tests and array scrubs find latent bad sectors before a rebuild does.
4. **Trust:** a weekly "all good" message, so that silence means something is broken.

## Non-goals
- Automatic drive replacement or array repair. Alerts only.
- Monitoring of anything besides disks and the array (CPU, containers, network).

## Anti-goals
- Config that a ZimaOS update silently wipes.
- Alerts so noisy they get muted.
- Anything that writes to the array, except the standard mdadm `check` scrub.

## Approaches considered
- **A. Scrutiny plus a small array watcher (chosen).** Scrutiny gives SMART history, a dashboard and attribute-based failure prediction. A small watcher covers the array status, the schedules and the heartbeat. Cost: two containers.
- **B. Host smartd plus `mdadm --monitor`.** Lightest option, but ZimaOS's read-only system files make the config fragile across updates.
- **C. One custom script container.** Smallest footprint, but no history or dashboard, and it reimplements what Scrutiny already does.

## Design
**Notifications:** ntfy, on the public ntfy.sh server with a long random topic name. *(My call: a self-hosted ntfy on the same server would go down along with the server.)* Priorities:
- urgent: degraded array, failed self-test
- high: SMART warning, temperature
- default: scrub and test results, weekly heartbeat

**1. Scrutiny** (`ghcr.io/analogj/scrutiny:master-omnibus`), installed as a ZimaOS custom app.
- Devices: `/dev/sda`–`/dev/sde`, with `/dev/sdb`–`/dev/sde` set to type `sat` in `collector.yaml`.
- Collector runs every 6 hours.
- Sends notifications through its built-in ntfy support (shoutrrr). It alerts on either the drive's own thresholds or Scrutiny's Backblaze-based failure prediction.
- Dashboard on a LAN port.

**2. md-watch container** (small Alpine image with smartmontools, bash, curl and cron), privileged, with access to `/proc/mdstat`, `/sys/block/md0/md` and the disks.
- Every 5 min: reads the state of `md0` (members up or down, and whether a resync, recovery or check is running with what progress). Sends a notification **on state change only**.
- Every 30 min: reads drive temperatures and alerts above 55 °C, at most once every 6 h per drive.
- Weekly, Sunday 03:00: a short self-test on each drive.
- Monthly, 2nd Sunday 03:00: a long self-test on each drive (about 7 h each, run in parallel).
- Monthly, 4th Sunday 03:00: `echo check > /sys/block/md0/md/sync_action`. Reports start, finish, duration and `mismatch_cnt`.
- Self-test results: the next run after a test reads the self-test log and alerts on any failure.
- Heartbeat, Monday 09:00: a summary covering array state, the temperature of each drive and the last test results.

**Persistence:** all config and state live under `/DATA/AppData/drive-monitor/`, with both containers run from one compose file imported as a ZimaOS custom app.

**Verification:**
- Send a test notification from each component.
- Run the watcher against fake `mdstat` files (healthy, degraded, recovering, checking) and confirm each produces the right alert.
- Run a short self-test for real.
- Confirm the Scrutiny dashboard shows all five drives.
- No real drive gets failed or pulled for testing.

## Left to the builder
- Exact cron times, and the wording of the alerts.
- How deployment happens (SSH from here or copy-paste), to be settled during the plan.
