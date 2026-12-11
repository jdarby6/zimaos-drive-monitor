# zimaos-drive-monitor

[![tests](https://github.com/jdarby6/zimaos-drive-monitor/actions/workflows/test.yml/badge.svg)](https://github.com/jdarby6/zimaos-drive-monitor/actions/workflows/test.yml)

Early warnings on your phone when a hard drive or an mdadm RAID array starts going bad, while there's still time to replace a drive calmly.

It was built after a RAID 5 drive failed unnoticed, and the resync that finally exposed it turned into weeks of data recovery. It runs as two Docker containers and sends alerts through [ntfy](https://ntfy.sh), so there's no account to create: install the ntfy phone app and subscribe to a private topic.

Made for **ZimaOS** (it shows up as a dashboard tile), but it runs on any Linux server with Docker and mdadm.

## What you get

| | |
|---|---|
| **RAID alerts** | Every md array is checked every 5 minutes. You hear about degraded, rebuilding, resyncing or missing arrays straight away, and daily until it's fixed. |
| **Drive health** | [Scrutiny](https://github.com/AnalogJ/scrutiny) collects SMART data every 6 hours and keeps a history dashboard. md-watch alerts when bad-sector counts go **up**, a drive runs hot, stops answering, or fails a self-test. |
| **Maintenance** | A weekly short SMART self-test, a monthly long one, and a monthly RAID scrub (`check`, which reads but never rewrites data). |
| **Proof it's alive** | A quiet daily "alive" ping and a Monday summary, plus an optional [Healthchecks.io](https://healthchecks.io) dead-man switch that alerts you from outside if the server or monitor goes silent. |
| **USB enclosures** | Drives behind USB bridges (DAS boxes such as ORICO or TerraMaster) are read with `smartctl -d sat` automatically. |

## Install

Requirements: Linux with Docker (Compose v2 or `docker-compose`), mdadm arrays, root access.

```bash
git clone https://github.com/jdarby6/zimaos-drive-monitor.git
sudo cp -r zimaos-drive-monitor/drive-monitor /DATA/drive-monitor   # ZimaOS; elsewhere e.g. /opt/drive-monitor
cd /DATA/drive-monitor
sudo bash install.sh
```

Any folder works, as long as its disk is **not** part of the arrays being monitored: the monitor has to keep working when the array is gone. On ZimaOS, `/DATA/drive-monitor` is always safe; `/DATA/AppData` can live on the RAID array. The installer warns if its folder is on an md array.

No `git`? Download and unpack the code instead: `curl -L https://github.com/jdarby6/zimaos-drive-monitor/archive/refs/heads/main.tar.gz | tar xz`, then copy `zimaos-drive-monitor-main/drive-monitor` as above.

The installer creates `.env` with a random private ntfy topic, starts both containers and sends a test push. It prints the topic to subscribe to in the ntfy app, and the dashboard URL (port 8090 by default).

Settings (port, which arrays and disks, temperature limit, ntfy server and access token, dead-man switch URL) are in `.env`; re-run `install.sh` after changing them, and after replacing, adding or removing a drive.

**Full details:** the [drive-monitor guide](drive-monitor/README.md) covers the schedule, what each alert means and what to do about it, settings, and troubleshooting.

## Security

Read [SECURITY.md](SECURITY.md) before installing. In short: both containers run **privileged** (raw disk access is needed for SMART and the scrub), and on public ntfy.sh **the topic name is the only thing protecting your alerts**.

## Development

The tests run in Docker against sample `/proc/mdstat` and `smartctl` output and never touch real drives:

```bash
drive-monitor/md-watch/run-tests.sh
```

GitHub Actions runs them on every push and publishes the multi-arch (amd64/arm64) `md-watch` image to `ghcr.io/jdarby6/zimaos-drive-monitor/md-watch`. [docs/](docs/) holds the original design and implementation plan.

## Credits

Built on [Scrutiny](https://github.com/AnalogJ/scrutiny), [smartmontools](https://www.smartmontools.org/), Linux md/mdadm, [ntfy](https://ntfy.sh) and (optionally) [Healthchecks.io](https://healthchecks.io).

## License

[MIT](LICENSE). Scrutiny is a separate project, also MIT licensed.
