# Declarative Homelab

**My management services as version-controlled configuration: Docker Compose, Authentik identity blueprints, access routing and backup/recovery scripts.**

[Architecture guide](https://github.com/nazmur96/workstation-architecture) · [NixOS workstation](https://github.com/nazmur96/NixOS) · [DevOps learning projects](https://github.com/nazmur96/devops-sre-projects)

This public repository documents my own environment. Hostnames and service paths refer to that environment; adapt them before reuse. Credential values and runtime data are kept outside Git.

## What is here

| Area | Configuration and notes |
| :--- | :--- |
| Identity | [Authentik](https://github.com/nazmur96/homelab/tree/main/authentik): Compose and declarative SAML/OIDC/proxy blueprints |
| Dashboard and access | [Homepage](https://github.com/nazmur96/homelab/tree/main/homepage), [Caddy](https://github.com/nazmur96/homelab/tree/main/caddy) and [routing script](https://github.com/nazmur96/homelab/blob/main/serve.sh) |
| Bookmarks | [Linkwarden](https://github.com/nazmur96/homelab/tree/main/linkwarden) with identity-provider integration |
| Password service and recovery | [Vaultwarden](https://github.com/nazmur96/homelab/tree/main/vaultwarden): Compose, bootstrap, backups and restore tests |

## Environment and operating guide

Declarative state for `management-1` (Hetzner Cloud, 2 vCPU / 4GB / 40GB).

**Git is the source of truth.** The server clones this repo read-only via a
deploy key and never gets edited by hand. A `*.bak` or `*.pre-something` file
beside a live config means that rule was broken.

| Stack | URL | Exposure |
|---|---|---|
| homepage | https://management-1.tail8cb9b0.ts.net:3001 | tailnet only |
| agent-brain (graphiti) | https://management-1.tail8cb9b0.ts.net:8443 | tailnet only |
| authentik | https://management-1.tail8cb9b0.ts.net:9443 | tailnet only |
| linkwarden | https://management-1.tail8cb9b0.ts.net:3002 | tailnet only |
| Orca | Tailscale address, port 6768 | tailnet only |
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

| Blueprint | Covers |
|---|---|
| `aws-saml.yaml` | AWS SAML federation |
| `linkwarden-oidc.yaml` | Linkwarden OIDC provider + application |
| *(none yet)* | **Homepage proxy provider -- still database-only** |

Applying a blueprint to a running instance *adopts* matching objects rather
than duplicating them, so these were written by reading the live database
first and are a no-op against it. Client secrets are referenced as `!Env BP_*`
and live in `/etc/authentik/secrets.env`; a client secret in git is a
published secret.

Recreating Authentik needs the env file, because compose.yaml interpolates
`${PG_PASS}` and `${AUTHENTIK_SECRET_KEY}`:

    ssh mgmt 'sudo docker compose --env-file /etc/authentik/secrets.env \
      -f /opt/homelab/authentik/compose.yaml up -d server worker'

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
| Max session | 14400s / four hours (must match the SessionDuration mapping) |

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

## Orca

Run `sudo bash /opt/homelab/orca/install.sh` on `management-1` to install the pinned Linux releases of headless Orca, Codex, and Claude Code and enable `orca-server.service`. The service runs under its own user and binds to the host's Tailscale IPv4 address. Its workspace and Orca profile are under `/var/lib/orca-server`.

```sh
systemctl is-active orca-server.service
sudo -u orca-server -H env XDG_RUNTIME_DIR=/run/orca-server /opt/orca-server/bin/orca-ide pair --mobile --address "$(tailscale ip -4)"
```

## Vaultwarden recovery reference

Vaultwarden is retired. Its Compose configuration is retained under the `retired` profile along with the backup and restore scripts. The vault data is in `/var/lib/vaultwarden/data` and the existing snapshots are in `/var/backups/vaultwarden`.

The following notes describe the former deployment and its recovery paths.

https://management-1.tail8cb9b0.ts.net:3003 — tailnet only, **not** behind SSO.

Use the official Bitwarden clients (browser extension, phone, desktop) and
point them at that URL as a self-hosted server. The encryption happens in the
client; the server only ever stores encrypted blobs.

**Why it is not behind Authentik.** It is the break-glass vault. The password
that fixes Authentik cannot live behind Authentik. The Bitwarden clients also
speak the API directly and cannot complete a proxy login flow.

**Two credentials do not live here, and must not:**

| Credential | Lives in | Because |
|---|---|---|
| Tailscale login (Google/GitHub) | KeePassXC | reaching this vault requires the tailnet |
| Vaultwarden master password | KeePassXC | it is the key to everything else |

Everything else goes in Vaultwarden. `~/Passwords.kdbx` shrinks to about five
bootstrap credentials and stops being a daily tool.

### Backups

A password vault you cannot restore is worse than no vault, because you will
delete the copies elsewhere and trust it.

| What | Where | When |
|---|---|---|
| nightly snapshot | `/var/backups/vaultwarden`, 14 kept | `vaultwarden-backup.timer`, 03:17 UTC |
| offsite copy | laptop `~/backups/vaultwarden`, 10 kept | `vaultwarden/pull-backup.sh`, manual |

    sudo systemctl start vaultwarden-backup.service   # take one now
    systemctl list-timers vaultwarden-backup.timer    # when is the next
    ~/orca/projects/homelab/vaultwarden/pull-backup.sh  # pull it to the laptop

The nightly snapshot protects you from a mistake. It does not protect you from
losing the server, because it is *on* the server — `pull-backup.sh` is the only
step that does.

`backup.sh` uses `sqlite3 .backup`, never `cp`. SQLite in WAL mode keeps recent
writes in `db.sqlite3-wal`; copying the main file alone yields a database that
opens cleanly and is missing your newest entries. It then runs
`PRAGMA integrity_check` **on the copy** and exits non-zero on failure, so a
corrupt archive never quietly replaces a good one.

### Proving a restore

    sudo /opt/homelab/vaultwarden/restore-test.sh

Unpacks the newest archive into a throwaway Vaultwarden on port 3999, runs the
migrations, and reports the user and item counts the restored server can
actually see. Run it after any change to the backup path.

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
