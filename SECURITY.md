# Security

## What this software can do on your server

Both containers run with `privileged: true`:

- **Scrutiny** and **md-watch** need raw access to every disk to read SMART data and start self-tests.
- **md-watch** also writes to `/sys/block/mdX/md/sync_action` to start the monthly scrub (`check`: reads and compares only, never rewrites data).

A privileged container is effectively root on the host. Only run images you trust: the official Scrutiny image, and md-watch either built from this repository by `install.sh` (`BUILD_LOCAL=1`) or the image this repository's GitHub Actions workflow publishes.

md-watch never writes to your disks or arrays beyond starting SMART self-tests and the `check` scrub. It does not use mdadm and never adds, removes or re-creates array members.

## Alert privacy

On public ntfy.sh, **anyone who knows your topic name can read your alerts and send fake ones.** Alerts contain your server's hostname, array names and states, disk names and temperatures; never passwords or file contents.

- `install.sh` generates a random 32-character topic. Don't shorten it or reuse a guessable name.
- `.env` (which holds the topic, any access token and the optional `HEALTHCHECK_URL`) and Scrutiny's generated `scrutiny.yaml` are created readable by root only. Both are git-ignored; don't commit them.
- For stronger protection, run your own ntfy server with access control, or use ntfy with reserved topics, and set `NTFY_URL` and `NTFY_TOKEN` in `.env`.

If you set `HEALTHCHECK_URL`, treat it like the topic: anyone who has it can send fake "all well" pings and hide a real outage. md-watch never writes it to its logs.

## Network exposure

The Scrutiny dashboard listens on port 8090 (`SCRUTINY_PORT`) with **no login**. Keep it on your LAN; don't forward it through your router.

## Reporting a problem

Please report security issues privately through GitHub's **Report a vulnerability** button on the repository's Security tab rather than in a public issue.
