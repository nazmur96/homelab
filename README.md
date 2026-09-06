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

## Identity (Authentik)

Admin UI: https://management-1.tail8cb9b0.ts.net:9443 — tailnet only.

`authentik/blueprints/*.yaml` is applied on startup and is the source of truth
for Authentik's own configuration. Objects created by clicking in the UI exist
only in Postgres; add them here or they are drift.

### AWS SAML federation

Log into AWS by clicking **AWS** in the Authentik application library, or:

    https://management-1.tail8cb9b0.ts.net:9443/application/saml/aws/sso/binding/init/

AWS never contacts this server — the browser carries a signed assertion, which
is why a tailnet-only IdP can federate into a public cloud.

**The AWS half is still imperative.** These were created with the CLI in
account `750702271569` and are not yet in code (Terraform is the eventual home):

| Resource | Value |
|---|---|
| IAM SAML provider | `arn:aws:iam::750702271569:saml-provider/authentik` |
| IAM role | `arn:aws:iam::750702271569:role/AuthentikAdmin` |
| Role policy | `AdministratorAccess` |
| Max session | 3600s (must match the SessionDuration mapping) |

Re-uploading metadata is required if the SAML signing certificate is ever
rotated, or if the Authentik hostname changes.

**Break-glass:** the `iam_main` IAM user still has its own password and access
keys. Do not delete it — it is the way back in if Authentik is unavailable.

## Which login each service uses, and why

Three integration styles, one per service, chosen by what the app supports:

| Service | Style | Why |
|---|---|---|
| AWS | **SAML** | AWS only accepts SAML from an external IdP |
| Homepage | **Proxy / forward-auth** | it has no login at all, so Caddy asks on its behalf |
| Linkwarden | **OIDC** | it speaks OIDC natively; a proxy gate would mean logging in twice |

Do not put Authentik in front of an app that already handles its own users.
Every service here keeps a break-glass path that does not depend on Authentik:
AWS keeps the `iam_main` user, Linkwarden keeps email/password login.

## Memory budget (4GB host)

Linkwarden is deployed lean and is the first thing to revisit after a RAM
upgrade:

- no meilisearch (~150MB saved; search falls back to the database)
- `mem_limit` 1g on linkwarden, 256m on its postgres
- `ARCHIVE_TAKE_COUNT=1` and reduced buffers, because page archiving spawns
  headless Chromium and spikes hard

The caps exist so a runaway archive job is killed instead of racing Authentik
for memory -- the kernel picks its victim by size, and unbounded that could be
the identity provider.
