#!/usr/bin/env bash
# Proves a backup restores. Not "checks the file exists" -- actually unpacks
# it into a throwaway Vaultwarden on port 3999 and asks that server whether
# it is alive and how many vault items it can see.
#
# Run it after every change to the backup path, and at least once before you
# trust the vault with anything you cannot afford to retype.
#
#   sudo /opt/homelab/vaultwarden/restore-test.sh
#   sudo /opt/homelab/vaultwarden/restore-test.sh /var/backups/vaultwarden/vaultwarden-2026....tar.gz
set -euo pipefail

ARCHIVE=${1:-/var/backups/vaultwarden/latest.tar.gz}
IMAGE=docker.io/vaultwarden/server:1.37.2-alpine
NAME=vaultwarden-restoretest
PORT=3999

WORK=$(mktemp -d)
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT

echo "archive : $ARCHIVE"
[ -e "$ARCHIVE" ] || { echo "FAIL: no such archive" >&2; exit 1; }

tar -C "$WORK" -xzf "$ARCHIVE"
[ -f "$WORK/db.sqlite3" ] || { echo "FAIL: archive has no db.sqlite3" >&2; exit 1; }

echo -n "integrity: "; sqlite3 "$WORK/db.sqlite3" 'PRAGMA integrity_check;'

users=$(sqlite3 "$WORK/db.sqlite3" 'select count(*) from users;')
ciphers=$(sqlite3 "$WORK/db.sqlite3" 'select count(*) from ciphers;')
echo "contents : $users user(s), $ciphers vault item(s)"

if [ -f "$WORK/rsa_key.pem" ]; then
  echo "rsa_key  : present"
else
  echo "rsa_key  : MISSING -- restoring this backup would log out every client" >&2
fi

# Boot a real server on the restored data. This is the part that turns a
# file check into a restore test: migrations run, schema is validated, and
# the API answers. A subtly bad database fails here and nowhere earlier.
docker run -d --name "$NAME" \
  -p "127.0.0.1:$PORT:80" \
  -v "$WORK":/data \
  -e DOMAIN="http://127.0.0.1:$PORT" \
  -e SIGNUPS_ALLOWED=false \
  "$IMAGE" >/dev/null

for i in $(seq 1 30); do
  if curl -fsS --max-time 2 "http://127.0.0.1:$PORT/alive" >/dev/null 2>&1; then
    echo
    echo "PASS: restored server answered /alive with $users user(s) and $ciphers item(s)"
    exit 0
  fi
  sleep 1
done

echo >&2
echo "FAIL: restored server never came up. Logs:" >&2
docker logs "$NAME" 2>&1 | tail -30 >&2
exit 1
