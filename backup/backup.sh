#!/usr/bin/env bash
# Mirror the Immich library to the backup disk, keeping deleted files for RETENTION_DAYS.
# Usage: backup.sh [--dry-run]
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=backup.conf
source "${script_dir}/backup.conf"

extra=()
if [[ "${1:-}" == "--dry-run" ]]; then
  extra+=(--dry-run)
fi

log() { printf '%s %s\n' "$(date --iso-8601=seconds)" "$*"; }

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  log "another backup is already running; exiting" >&2
  exit 1
fi

# Guard against --delete wiping the backup when a disk is missing or empty.
if [[ ! -d "$SRC" ]] || [[ -z "$(ls -A "$SRC" 2>/dev/null)" ]]; then
  log "source ${SRC} is missing or empty; refusing to run" >&2
  exit 1
fi
if ! mountpoint -q "$DEST_MOUNT"; then
  log "destination mount ${DEST_MOUNT} is not mounted; refusing to run" >&2
  exit 1
fi
if [[ ! -d "$DEST" ]]; then
  log "destination ${DEST} is missing; refusing to run" >&2
  exit 1
fi
dest_path="$(realpath -e -- "$DEST")"
mount_path="$(realpath -e -- "$DEST_MOUNT")"
if [[ "$dest_path" != "$mount_path" && "$dest_path" != "${mount_path%/}/"* ]]; then
  log "destination ${DEST} is outside ${DEST_MOUNT}; refusing to run" >&2
  exit 1
fi

today="$(date +%F)"
current="${DEST}/current"
deleted="${DEST}/_deleted"
mkdir -p "$current" "$deleted"

log "starting rsync ${SRC} -> ${current}"
rsync -aH --numeric-ids --partial --delete --stats \
  --backup --backup-dir="${deleted}/${today}" \
  "${extra[@]}" "$SRC" "${current}/"

if [[ ${#extra[@]} -eq 0 ]]; then
  find "$deleted" -mindepth 1 -maxdepth 1 -type d -mtime "+${RETENTION_DAYS}" -exec rm -rf -- {} +
fi
log "backup complete"
