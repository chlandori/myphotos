#!/usr/bin/env bash
# Install or remove the Immich backup systemd units. Usage: install.sh [--uninstall]
set -euo pipefail

backup_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
unit_dir=/etc/systemd/system
run_user="${SUDO_USER:-$(id -un)}"

if [[ $EUID -ne 0 ]]; then
  exec sudo "$0" "$@"
fi

if [[ "${1:-}" == "--uninstall" ]]; then
  systemctl disable --now immich-backup.timer 2>/dev/null || true
  rm -f "${unit_dir}/immich-backup.service" "${unit_dir}/immich-backup.timer"
  systemctl daemon-reload
  echo "Removed immich-backup units."
  exit 0
fi

if [[ "$run_user" == "root" ]]; then
  echo "Run this as the user that should own the backup (not directly as root)." >&2
  exit 1
fi

chmod +x "${backup_dir}/backup.sh"
sed -e "s|@BACKUP_DIR@|${backup_dir}|g" -e "s|@USER@|${run_user}|g" \
  "${backup_dir}/systemd/immich-backup.service" >"${unit_dir}/immich-backup.service"
install -m 0644 "${backup_dir}/systemd/immich-backup.timer" "${unit_dir}/immich-backup.timer"

systemd-analyze verify "${unit_dir}/immich-backup.service" "${unit_dir}/immich-backup.timer"
systemctl daemon-reload
systemctl enable --now immich-backup.timer
systemctl list-timers immich-backup.timer --no-pager
