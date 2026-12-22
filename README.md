
# My Photos

A personal photo cloud using [Immich](https://immich.app/), Docker Compose, and a named [Tailscale Service](https://tailscale.com/docs/features/tailscale-services). The project follows the manual helper-script approach of [homelab](https://github.com/chlandori/homelab). Immich listens on the host's loopback interface; Tailscale Serve provides HTTPS access within the tailnet.

The Compose file is based on the [Immich v4.0.0 release](https://github.com/immich-app/immich/releases/tag/v4.0.0). It includes Immich server, machine learning, Valkey, and PostgreSQL using the upstream CPU defaults.

## Prerequisites

- A Linux host with [Docker Engine and Docker Compose](https://docs.docker.com/engine/install/), sufficient memory and disk space, and the `docker compose` command available to your user.
- Tailscale installed and connected on the host and client devices. Named Tailscale Services require a compatible client (v1.86.0 or later on the host), a **tagged host identity**, an admin-defined service, and either host approval or an auto-approval policy.
- MagicDNS and HTTPS enabled as required by Tailscale, and tailnet access rules allowing your devices to reach the service. See [Tailscale Services](https://tailscale.com/docs/features/tailscale-services) for current requirements; older Linux clients may need to accept routes.

## First-time setup

1. Copy the project to the Docker host. In its directory, create the configuration:

   ```bash
   cp .env.example .env
   chmod 600 .env
   ```

2. Edit `.env` and set `DB_PASSWORD` to a unique random alphanumeric password. For example, generate one with:

   ```bash
   python3 -c 'import secrets, string; print("".join(secrets.choice(string.ascii_letters + string.digits) for _ in range(32)))'
   ```

   Set `UPLOAD_LOCATION` and `DB_DATA_LOCATION` as needed, and optionally set `TZ`. The defaults are directories alongside the Compose file. PostgreSQL must be on local storage, not a network share. Ensure the storage locations exist, have enough space, and permit the relevant container users to write. Keep `./cache`, used by the Immich server, on fast storage if possible. Do not commit `.env` or your photo data.

3. Start the stack and inspect its status:

   ```bash
   bash start.sh
   docker compose ps
   docker compose logs --tail=100
   ```

   The first start downloads images and may take some time. The server is published only on `127.0.0.1:2283`, not directly on the host's LAN interfaces. No database or Valkey port is published.

4. In the Tailscale admin console, define the service `immich` with endpoint `tcp:443`, ensure this host has a tag-based identity, and configure the required access policies. On the host run:

   ```bash
   bash tailserve.sh
   tailscale serve status
   ```

   Approve the host advertisement in the admin console if it is not auto-approved. Tailscale provisions HTTPS for the service name. See the [Tailscale Services setup guide](https://tailscale.com/docs/features/tailscale-services) for the exact administration steps.

5. From a device connected to your tailnet, open the URL reported by Tailscale, typically `https://immich.<tailnet-name>.ts.net`, and create the administrator account during Immich onboarding. Use this same HTTPS URL in the Immich mobile app. Verify photo and large-video uploads from a tailnet device.

## Operations

Run helpers with `bash` from any working directory:

```bash
bash /path/to/myphotos/start.sh       # Start
bash /path/to/myphotos/stop.sh        # Stop; preserve persistent data
bash /path/to/myphotos/tailserve.sh   # Advertise HTTPS to the tailnet
bash /path/to/myphotos/tailrm.sh      # Drain and remove only svc:immich on this host
```

Stopping the Compose stack does not remove its persistent storage or the Tailscale configuration. `tailrm.sh` drains the service, then prompts before clearing its host configuration; wait for active connections to finish before confirming. It does not remove the service definition in the admin console or affect other Tailscale services.

## Backups and recovery

The `backup/` folder provides a nightly rsync mirror of the library (`/mnt/storage1/immich/library/`) to `/mnt/wdred/immich-backup/current`, run by a systemd timer at 03:00 America/New_York. Files deleted or replaced at the source are kept in `/mnt/wdred/immich-backup/_deleted/<date>` for 30 days. Edit `backup/backup.conf` to change paths or retention.

On Ubuntu, install the backup and permissions tools:

```bash
sudo apt update
sudo apt install rsync acl
```

Run the following as the non-root user that will run the backup. These ACLs grant that user read access to existing source files and write access to the destination, and set default ACLs for new entries. They modify permissions on existing files and require filesystem ACL support. Replace the paths if you changed `backup/backup.conf`; `DEST` must already exist on the mounted backup disk.

```bash
BACKUP_USER="$(id -un)"
if mountpoint -q /mnt/wdred && test -d /mnt/wdred/immich-backup; then
  sudo find /mnt/storage1/immich/library -xdev \( -type f -o -type d \) -exec setfacl -m "u:${BACKUP_USER}:rX" {} + &&
  sudo find /mnt/storage1/immich/library -xdev -type d -exec setfacl -m "d:u:${BACKUP_USER}:rX" {} + &&
  sudo find /mnt/wdred/immich-backup -xdev \( -type f -o -type d \) -exec setfacl -m "u:${BACKUP_USER}:rwX" {} + &&
  sudo find /mnt/wdred/immich-backup -xdev -type d -exec setfacl -m "d:u:${BACKUP_USER}:rwx" {} +
else
  echo "Mount /mnt/wdred and create its immich-backup directory first." >&2
fi
```

The user also needs execute (traverse) access to the parent directories; inspect them with `namei -l /mnt/storage1/immich/library` and `namei -l /mnt/wdred/immich-backup`. The `-xdev` commands do not cover nested filesystems. Applications can restrict inherited ACLs on new files, so verify future backups can still read them.

```bash
bash backup/backup.sh --dry-run   # preview a run
bash backup/install.sh            # install and enable the timer (uses sudo; service runs as the invoking user)
sudo systemctl start immich-backup.service   # run now
systemctl list-timers immich-backup.timer
journalctl -u immich-backup.service
bash backup/install.sh --uninstall
```

The user must be able to read the whole library and write to the destination. The script refuses to run if the source is empty, `DEST_MOUNT` is not mounted, or the existing `DEST` directory resolves outside that mount. If changing paths, also update the mount and write paths in `backup/systemd/immich-backup.service` and reinstall the units. To restore, rsync from `current/` (or `_deleted/<date>/`) back to the library with the stack stopped.

**This mirror alone is not a complete strategy.** Immich's scheduled database dumps are stored under `UPLOAD_LOCATION/backups`, so the rsync copies them, but they are not an independent backup and do not contain the photos or videos. The mirror is on the same host; keep another copy elsewhere. Back up the media and a consistent database dump to separate storage, preferably using a 3-2-1 strategy. For a consistent snapshot, follow the [Immich backup and restore guide](https://docs.immich.app/administration/backup-and-restore/); if backing up while the server is running, back up the database first and the files second. Keep original data intact until a restore to a separate test environment has been verified.

The model cache can be recreated. The server's `./cache`, database directory, and media directory persist across normal container restarts. Do not use `docker compose down -v` as routine cleanup.

## Updates

Before upgrading, make and verify a backup and read the [Immich upgrade guide](https://docs.immich.app/install/upgrading/) and release notes for all intervening versions and migrations. Update mobile clients as recommended by Immich. Compare the target release's downloadable `docker-compose.yml` and `example.env` against this project, retain the loopback-only port binding, and update the Compose file and `IMMICH_VERSION` in `.env` together. Then run:

```bash
docker compose pull
docker compose up -d
docker compose ps
```

Do not assume downgrading an upgraded database is supported. Review the release notes before changing PostgreSQL image versions.
