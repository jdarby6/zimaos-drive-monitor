# zimaos-drive-monitor

Early-warning alerts for a ZimaOS home server's drives and its mdadm RAID 5 array (a USB DAS). Alerts go to your phone through [ntfy](https://ntfy.sh).

- **[drive-monitor/](drive-monitor/README.md):** the app (Scrutiny plus the `md-watch` container), install steps, and what each alert means.
- **[docs/](docs/):** the design and the implementation plan.

Run the tests (needs Docker):

```bash
drive-monitor/md-watch/run-tests.sh
```
