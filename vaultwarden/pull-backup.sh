#!/usr/bin/env bash
# Runs on the LAPTOP, not the server. Copies the newest server-side backup
# down to local disk.
#
# Why this exists: the nightly backup on management-1 protects you from a
# mistake -- a bad upgrade, a deleted entry, a corrupt database. It does not
# protect you from losing management-1, because it is on management-1. This
# is the only step that makes the backup survive the server.
#
#   ~/orca/projects/homelab/vaultwarden/pull-backup.sh
set -euo pipefail
umask 077

DEST=${1:-$HOME/backups/vaultwarden}
KEEP=10
HOST=mgmt

mkdir -p "$DEST"
chmod 700 "$DEST"

remote=$(ssh "$HOST" 'readlink -f /var/backups/vaultwarden/latest.tar.gz')
name=$(basename "$remote")

if [ -f "$DEST/$name" ]; then
  echo "already have $name"
else
  scp -q "$HOST:$remote" "$DEST/$name"
  chmod 600 "$DEST/$name"
  echo "pulled $name  $(du -h "$DEST/$name" | cut -f1)"
fi

ls -1t "$DEST"/vaultwarden-*.tar.gz | tail -n +$((KEEP + 1)) | xargs -r rm -f
echo "$(ls -1 "$DEST"/vaultwarden-*.tar.gz | wc -l) local copies in $DEST"
