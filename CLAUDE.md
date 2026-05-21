---
name: terteform-workspace
description: Terteform workspace guide for AI coding agents (Claude Code and pi.dev). Docker-based security harness constraining filesystem and network access.
skills:
  - .pi/skills/terteform/
  - .pi/skills/llm-models/
formats:
  - sh
  - md
  - conf
---

# Terteform Workspace

AI coding agent workspace guide for both Claude Code and pi.dev.

## Project Overview

Terteform is a Docker-based security harness for running AI coding agents (specifically pi.dev) in an isolated, network-controlled environment. It constrains filesystem access and enforces egress domain whitelisting to minimize the blast radius of autonomous agent operations.

**Core Philosophy**: Terteform is the tin (Docker container), pi.dev is the pie (the agent). The tin exists to constrain what the pie can do.

## Available Skills

When working in this repository, specialized skills are available:

| Skill | Invocation | Purpose |
|-------|------------|---------|
| **terteform** | `/terteform` | Container management, proxy control, Docker/OrbStack setup |
| **llm-models** | `/llm-models` | Local LLM lifecycle: download, start, stop, health checks |

See `.pi/skills/*/SKILL.md` for full skill documentation.

## Common Commands

All commands run from repository root via the central Makefile:

### First-Time Setup
```bash
make setup           # Build image + symlink terte to ~/bin
```

### Daily Usage
```bash
cd ~/code/my-project
terte               # Launch pi.dev in isolated container for this project
```

### Container Management
```bash
make build          # Update image (only rebuilds pi layer if version changed)
make rebuild        # Full no-cache rebuild
make list           # List all terte containers
make stop-all       # Stop all running containers
```

### Network Proxy (Egress Control)
```bash
make proxy-audit    # Discovery mode: allow all, log everything
make proxy-enforce  # Production mode: whitelist only
make proxy-domains  # Show domains contacted during audit
make proxy-logs     # Tail live proxy logs
```

### Local LLM Management
```bash
make llm-list                    # Show all models + status
make llm-download MODEL=<id>     # Download from HuggingFace
make llm-start    MODEL=<id>     # Start server (port in models.conf)
make llm-stop     MODEL=<id>     # Stop server
make llm-logs     MODEL=<id>     # Tail server log
make llm-status   MODEL=<id>     # Full status: path, port, running, disk
make llm-remove   MODEL=<id>     # Delete weights (prompts first)
```

## Architecture

### Directory Structure
```
terteform/
├── Makefile              # Central command dispatch to sub-makefiles
├── docker/
│   ├── Dockerfile        # node:22-alpine + git + pi (pi is last layer)
│   ├── terte             # Launcher: docker run --rm -it wrapper
│   ├── terte-init.sh     # Runs inside container: title + banner + pi
│   ├── plugin-init.sh    # Service discovery + config injection
│   ├── runtime-detect.sh # Auto-detect OrbStack/Docker/Podman
│   ├── Makefile          # Docker-specific targets
│   └── squid/            # Egress proxy configuration
│       ├── compose.yml
│       ├── whitelist.txt # Domain allowlist
│       ├── squid.conf    # Enforce mode
│       └── squid-audit.conf
├── llm-manager/          # Local LLM lifecycle (runs on Mac host)
│   ├── Makefile
│   ├── llm.sh            # Lifecycle manager script
│   ├── models.conf       # Shared registry (commented examples only)
│   ├── models.local.conf # Personal active models (gitignored)
│   ├── models.json       # Auto-generated pi provider config
│   ├── models/           # Downloaded weights (gitignored)
│   └── fixes/            # Per-model post-download scripts
├── docs/
│   └── security.md       # Full threat model and IT security reference
└── .pi/skills/           # Pi skill definitions
    ├── terteform/
    └── llm-models/
```

### Container Architecture

**Filesystem isolation:**
- `/workspace` — bind-mount from Mac project directory (full read/write)
- `/home/piuser` — named volume `terte_home_<dirname>` (persists pi tools/config)
- Container is ephemeral (`--rm`) — removed on exit, volumes survive

**Network architecture:**
- Bridge network `terteform_restricted_net`
- All HTTP/HTTPS → Squid proxy → whitelist enforcement
- `host.docker.internal:<port>` → Mac host (bypasses proxy, for local LLM)

**Runtime detection:**
- Auto-detects OrbStack / Docker Desktop / Podman
- Cached in `docker/.runtime` (gitignored)
- Re-detect: `rm docker/.runtime && make runtime-detect`

### Plugin System

Plugins wire external services (MCP servers, local LLMs) into pi at startup via health-checked YAML manifests.

**Discovery tiers** (later overrides earlier):
1. Bundled — `plugins/` (baked into image)
2. Global — `~/.terte/plugins/` (all projects)
3. Project — `.terte/plugins/` (this project only)

**Bundled plugins:**
- `synthesis-kcp` — Synthesis MCP knowledge server (port 8765)
- `local-llm` — Local model server (port 8001, auto-discovers via `/v1/models`)

If service health check fails, plugin skips silently. Container always starts.

### Local LLM Integration

**Key principle:** Personal model choices never committed to git.

**Flow:**
1. Models defined in `llm-manager/models.conf` (commented) or `models.local.conf` (active, gitignored)
2. `make llm-start MODEL=<id>` starts server, generates `models.json`
3. `plugin-init` at container startup probes port 8001, reads `/v1/models`, injects config into pi
4. Pi sees local model as a provider (no manual config needed)

**Column format in conf files:**
```
id                    type   hf_repo              port   extra
my-model              mlx    user/repo            8001   -
another-model         gguf   user/repo            8002   filename.gguf
```

### Security Model

Read `docs/security.md` for full threat model. Key points:

**What's protected:**
- Filesystem scoped to project directory only
- Network egress limited to whitelisted domains
- LLM provider restricted to vetted endpoints (Azure OpenAI default)

**Accepted risks:**
- Agent has full read/write on mounted project (git history is primary recovery)
- Bash tool unrestricted inside container (roadmap item)
- Container escape depends on runtime security

**Network discovery workflow:**
```bash
make proxy-audit      # Allow all + log
terte                 # Exercise agent workflow
make proxy-domains    # See what was contacted
# Edit docker/squid/whitelist.txt
make proxy-enforce    # Lock down
```

## Development Workflow

### Adding a Domain to Whitelist

1. Run in audit mode: `make proxy-audit`
2. Reproduce the blocked request
3. Check logs: `make proxy-domains`
4. Edit `docker/squid/whitelist.txt`:
   ```
   .example.com        # wildcard subdomain match
   exact.example.com   # exact hostname only
   ```
5. Re-enforce: `make proxy-enforce`

### Activating a Local Model

1. Copy template if needed: `cp llm-manager/models.local.conf.example llm-manager/models.local.conf`
2. Uncomment or add model entry in `models.local.conf`
3. Download: `make llm-download MODEL=<id>`
4. Start: `make llm-start MODEL=<id>` (auto-generates `models.json`)
5. Launch `terte` — pi will auto-discover the model

### Adding a Model to Shared Registry

Add commented example to `llm-manager/models.conf`:
```
# id                              type   hf_repo                    port   extra
# unsloth-gemma-4-E4B-it-MLX-8bit mlx    unsloth/gemma-4-E4B-it-MLX 8001   -
```

If model needs post-download fixes, create `llm-manager/fixes/<id>.sh` (receives `$1=MODEL_DIR`).

### Updating Pi Version

```bash
make build                      # Auto-fetches latest from npm
make build PI_VERSION=0.74.0    # Pin specific version
```

Pi is the last Dockerfile layer — only that layer rebuilds on version change.

## Important Constraints

- **No sensitive data in scope**: Don't mount projects with credentials, production data, or PII
- **Git workflow is recovery**: Commit frequently; container can corrupt workspace but not history
- **Whitelist is deliberate**: Don't add domains without reviewing necessity
- **models.conf is public**: Only add commented examples; active models go in `models.local.conf`
- **Pi autonomy**: Pi runs without per-action approval; review via `git diff` after task completion

## Configuration Files

- `.env` — Secrets (API keys, never committed). Copy from `.env.example`
- `docker/.runtime` — Cached container runtime (gitignored)
- `llm-manager/models.local.conf` — Active local models (gitignored)
- `llm-manager/models.json` — Auto-generated pi config (gitignored)

## Troubleshooting

**terte: command not found**
```bash
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc
```

**Proxy network label warnings**
```bash
docker rm -f terte_egress_proxy
docker network rm terteform_restricted_net
terte
```

**fd/rg re-downloading every run**
Home volume was removed. Check: `docker volume ls | grep terte_home`

**Container name conflict**
Previous run didn't clean up:
```bash
docker rm -f terte_<dirname>
terte
```

**mlx_lm.server garbled responses**
Re-run chat template fix:
```bash
bash llm-manager/fixes/<model-id>.sh llm-manager/models/<model-id>
make llm-restart MODEL=<model-id>
```
