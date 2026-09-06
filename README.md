# homelab

Declarative state for `management-1` (Hetzner Cloud, 2 vCPU / 4GB / 40GB).

**Git is the source of truth.** The server clones this repo read-only via a
deploy key and never gets edited by hand. A `*.bak` or `*.pre-something` file
beside a live config means that rule was broken.

| Stack | URL | Exposure |
|---|---|---|
| homepage | https://management-1.tail8cb9b0.ts.net:3001 | tailnet only |
| agent-brain (graphiti) | https://management-1.tail8cb9b0.ts.net:8443 | tailnet only |
| agent-brain (claude-chat) | https://management-1.tail8cb9b0.ts.net | **PUBLIC** (Funnel) |

## The workflow

Edit here, commit, push, then pull on the server:

    git commit -am "..." && git push
    ssh mgmt 'cd /opt/homelab && git pull'

Config-only changes (`config/*.yaml`) take effect immediately -- Homepage
re-reads them. Changes to `compose.yaml` need a recreate:

    ssh mgmt 'sudo docker compose -f /opt/homelab/homepage/compose.yaml up -d'

Changes to exposure (which ports are served, which are public) need:

    ssh mgmt 'cd /opt/homelab && ./serve.sh'

## tailscale serve

`serve.sh` declares the full proxy config. Serve state lives in the tailscaled
daemon, not on disk, so this script is the only record of it. **Only port 443
is a public Funnel** -- because claude.ai must reach that MCP endpoint from
outside. Nothing else should become a funnel without a reason written here.

## Secrets

Not in this repo, by design. They live in `/etc/<stack>/secrets.env` on the
server and are passed with `--env-file`. SOPS + age is the eventual target.

## Server access

    ssh mgmt          # ~/.ssh/config on the laptop; key held by gpg-agent

The server pulls with a **read-only deploy key** (`~/.ssh/homelab_deploy`),
scoped to this repo only. It cannot push and cannot reach other repos.
