#!/usr/bin/env bash
# Nightly Vaultwarden backup. Runs on management-1 as root via
# vaultwarden-backup.timer. Lives in git so `git pull` updates it.
#
# The only thing that makes a backup real is that it restores. Two habits
# here exist for that reason and no other:
#
#   1. sqlite3 ".backup" instead of `cp`. SQLite in WAL mode keeps recent
#      writes in db.sqlite3-wal, NOT in db.sqlite3. Copying just the main
#      file while Vaultwarden is running produces a file that opens fine,
#      looks fine, and is missing your most recent entries -- the worst
#      possible failure, because it is silent. .backup takes the read lock
#      and pulls a consistent page-level snapshot.
#
#   2. integrity_check on the COPY, and exit non-zero if it fails. A corrupt
#      backup is worse than no backup: it occupies the slot where a good one
#      would be, and you find out only when you need it. Failing loudly means
#      systemd marks the unit failed and the previous good archive survives
#      retention because a failed run writes nothing.
set -euo pipefail
umask 077

DATA=/var/lib/vaultwarden/data
DEST=/var/backups/vaultwarden
OWNER=nazmurrakib          # so the laptop can pull without sudo
KEEP=14
STAMP=$(date -u +%Y%m%dT%H%M%SZ)

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$DEST"

sqlite3 "$DATA/db.sqlite3" ".backup '$WORK/db.sqlite3'"

check=$(sqlite3 "$WORK/db.sqlite3" 'PRAGMA integrity_check;')
if [ "$check" != "ok" ]; then
  echo "FATAL: backup db failed integrity_check: $check" >&2
  exit 1
fi

# rsa_key.pem is NOT optional. It signs the auth tokens; without it every
# client is logged out and must re-authenticate. config.json holds settings
# made through the admin panel. Both are plain files, safe to copy live.
for f in rsa_key.pem rsa_key.pub.pem config.json; do
  if [ -e "$DATA/$f" ]; then cp -a "$DATA/$f" "$WORK/"; fi
done
for d in attachments sends; do
  if [ -d "$DATA/$d" ]; then cp -a "$DATA/$d" "$WORK/"; fi
done

ARCHIVE="$DEST/vaultwarden-$STAMP.tar.gz"
tar -C "$WORK" -czf "$ARCHIVE" .
ln -sfn "vaultwarden-$STAMP.tar.gz" "$DEST/latest.tar.gz"

chown -R "$OWNER":"$OWNER" "$DEST"
chmod 700 "$DEST"
chmod 600 "$ARCHIVE"

# Prune oldest. -n +N keeps N, drops the rest.
ls -1t "$DEST"/vaultwarden-*.tar.gz | tail -n +$((KEEP + 1)) | xargs -r rm -f

echo "ok  $ARCHIVE  $(du -h "$ARCHIVE" | cut -f1)  ($(ls -1 "$DEST"/vaultwarden-*.tar.gz | wc -l) kept)"
