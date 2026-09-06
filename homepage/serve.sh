#!/usr/bin/env bash
# Publish Homepage on the tailnet over HTTPS with a real cert.
# Tailnet-only: NOT `tailscale funnel`, so it is never public.
# Idempotent -- safe to re-run.
set -euo pipefail
sudo tailscale serve --bg --https=3001 http://127.0.0.1:3001
sudo tailscale serve status
