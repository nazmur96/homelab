# homelab

Declarative state for `agent-brain-01` (Hetzner, 2 vCPU / 4GB / 40GB).

Git is the source of truth. Nothing here is edited on the server by hand --
change it here, commit, pull on the box. A `*.pre-something` backup file next
to a live config means that rule was broken.

| Stack | URL | Exposure |
|---|---|---|
| homepage | https://agent-brain-01.tail8cb9b0.ts.net:3001 | tailnet only |
| agent-brain (graphiti) | https://agent-brain-01.tail8cb9b0.ts.net:8443 | tailnet only |
| agent-brain (claude-chat) | https://agent-brain-01.tail8cb9b0.ts.net | **PUBLIC** (Funnel) |

## Deploy

    cd /opt/homelab/homepage
    sudo docker compose up -d
    ./serve.sh
