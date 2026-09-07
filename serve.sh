#!/usr/bin/env bash
# Declares the FULL tailscale serve/funnel config for management-1.
#
# Why this file exists: `tailscale serve` state lives in the daemon, not in a
# file. That makes it invisible drift -- exactly the problem this repo exists
# to stop. Run this and the daemon matches git. Idempotent: it resets first.
#
# EXPOSURE -- read before editing:
#   :3001  Homepage      tailnet only   (serve)
#   :8443  graphiti MCP  tailnet only   (serve)
#   :9443  Authentik     tailnet only   (serve)
#   :3002  Linkwarden    tailnet only   (serve)
#   :3003  Vaultwarden   tailnet only   (serve)
#   :443   claude-chat   *** PUBLIC INTERNET *** (funnel)
# Only :443 is public, because claude.ai must reach it from outside. Nothing
# else should ever become a funnel without a deliberate reason written here.
set -euo pipefail

HOST=management-1.tail8cb9b0.ts.net

echo "resetting serve config..."
sudo tailscale serve reset

echo "re-declaring..."
sudo tailscale serve --bg --https=3001 http://127.0.0.1:3001   # Homepage
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8000   # graphiti MCP
sudo tailscale serve --bg --https=9443 http://127.0.0.1:9000   # Authentik
sudo tailscale serve --bg --https=3002 http://127.0.0.1:3002   # Linkwarden
sudo tailscale serve --bg --https=3003 http://127.0.0.1:3003   # Vaultwarden
sudo tailscale funnel --bg --https=443 http://127.0.0.1:8001   # claude-chat, PUBLIC

echo
sudo tailscale serve status
echo
echo "expected URLs:"
echo "  https://$HOST:3001   Homepage      (tailnet)"
echo "  https://$HOST:8443   graphiti MCP  (tailnet)"
echo "  https://$HOST:9443   Authentik     (tailnet)"
echo "  https://$HOST:3002   Linkwarden    (tailnet)"
echo "  https://$HOST:3003   Vaultwarden   (tailnet)"
echo "  https://$HOST        claude-chat   (PUBLIC)"
