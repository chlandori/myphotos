# Copilot instructions

## Validation and operations

This is a Linux-hosted Docker Compose deployment; it has no application build or automated test suite. From the project directory, after creating `.env` from `.env.example`:

- Validate the resolved Compose configuration without printing credentials: `docker compose config --quiet`.
- Check all helper scripts: `bash -n start.sh && bash -n stop.sh && bash -n tailserve.sh && bash -n tailrm.sh`. Check one script with, for example, `bash -n tailserve.sh`.
- Start or stop the stack with `bash start.sh` or `bash stop.sh`; inspect it with `docker compose ps` and `docker compose logs --tail=100`.
- Inspect Tailscale routing with `tailscale serve status`. Runtime validation requires a configured Linux Docker host and tailnet.

## Architecture

`docker-compose.yml` runs Immich server, machine learning, Valkey and PostgreSQL. The server is published only on `127.0.0.1:2283`; the host's named Tailscale service `svc:immich` serves HTTPS on port 443 and proxies to that loopback address. Tailscale runs on the host, not in Compose. The named service also requires a tagged host, tailnet configuration and service approval as described in the README.

`start.sh` and `stop.sh` resolve their own directory before invoking Compose, so they work from any working directory. `tailserve.sh` advertises the named service; `tailrm.sh` drains it and prompts before clearing only that service's host configuration. Stopping Compose does not remove Tailscale configuration.

## Project invariants

- Keep the server loopback-only and do not publish PostgreSQL or Valkey ports. Keep the port and service name consistent between Compose, Tailscale helpers and README.
- `.env.example` documents Compose settings; keep it and the README aligned with configuration changes. Never commit `.env` or photo data. Database passwords must be unique and alphanumeric.
- Media lives at `UPLOAD_LOCATION`, PostgreSQL at `DB_DATA_LOCATION` on local storage, server cache at `./cache`, and the recreatable ML cache in the `model-cache` volume. Preserve persistent data; do not use `docker compose down -v` for routine cleanup.
- Before upgrades, verify a separate backup and review Immich release and migration notes. Compare the target upstream Compose and example environment files, update the Compose configuration and `IMMICH_VERSION` together, and retain the loopback binding. Review PostgreSQL image changes separately.
- Keep shell scripts compatible with Bash, use strict mode, and preserve LF line endings (`.gitattributes`).
