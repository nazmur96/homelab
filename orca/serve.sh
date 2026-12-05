#!/usr/bin/env bash
set -euo pipefail

address=$(tailscale ip -4)
exec /opt/orca-server/bin/orca-ide serve --no-pairing --port 6768 \
  --bind "$address" --pairing-address "$address"
