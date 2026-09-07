#!/usr/bin/env bash
# One-time setup on management-1: state directory, admin token, secrets file.
# Idempotent -- re-running will NOT regenerate an existing token.
#
#   sudo /opt/homelab/vaultwarden/bootstrap.sh
#
# The admin token is written to a file in your home directory, NOT printed,
# so it never lands in a terminal transcript or a shell history. Read it
# yourself, put it in KeePassXC, delete the file.
set -euo pipefail
umask 077

SECRETS=/etc/vaultwarden/secrets.env
DATA=/var/lib/vaultwarden/data
OWNER=nazmurrakib
OUT="/home/$OWNER/vaultwarden-admin-token.txt"

mkdir -p "$DATA" /etc/vaultwarden
chmod 700 /etc/vaultwarden

if [ -f "$SECRETS" ]; then
  echo "$SECRETS already exists -- leaving it alone."
  exit 0
fi

# The token you type into /admin. 36 random bytes; the point is that it is
# never chosen by a human and never reused.
TOKEN=$(openssl rand -base64 36 | tr -d '\n')
SALT=$(openssl rand -hex 16)

# Stored as an Argon2id PHC hash, not plaintext. A plaintext ADMIN_TOKEN is
# visible to anyone who can run `docker inspect vaultwarden` -- which is
# anyone with docker access, i.e. anyone who is already root-equivalent, but
# also anything that scrapes container env for logging. Hashing costs nothing
# and removes the token from every place it does not need to be.
HASH=$(printf '%s' "$TOKEN" | argon2 "$SALT" -id -t 3 -m 16 -p 4 -e)

printf 'ADMIN_TOKEN=%s\n' "$HASH" > "$SECRETS"
chmod 600 "$SECRETS"

printf '%s\n' "$TOKEN" > "$OUT"
chown "$OWNER":"$OWNER" "$OUT"
chmod 600 "$OUT"

echo "wrote $SECRETS (hash only)"
echo "admin token written to $OUT -- read it, store it in KeePassXC, then:"
echo "    shred -u $OUT"
