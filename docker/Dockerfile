# ── terteform / docker/Dockerfile ────────────────────────────────────────────
# Layer order is deliberate: slow/stable things first, pi last.
# Pi is installed as the final layer so `make build` only re-runs that one
# step when a new version is available — everything above stays cached.
#
# Build context: repo root (one level above this file).
# `make build` and `make rebuild` pass `-f docker/Dockerfile ..` automatically.
# ─────────────────────────────────────────────────────────────────────────────
FROM node:22-alpine3.23

# ── System dependencies ───────────────────────────────────────────────────────
RUN apk add --no-cache \
    git \
    curl \
    ca-certificates \
    procps \
    bash

# ── Filesystem scaffolding ────────────────────────────────────────────────────
RUN mkdir -p /workspace /home/piuser && chmod 777 /home/piuser

# ── Session init script ───────────────────────────────────────────────────────
COPY docker/terte-init.sh /usr/local/bin/terte-init
RUN chmod +x /usr/local/bin/terte-init

# ── Plugin system ───────────────────────────────────────────────────────────
COPY docker/plugin-init.sh /usr/local/bin/plugin-init
RUN chmod +x /usr/local/bin/plugin-init
# Bundled plugin manifests — health-gated, activated only when service is running
COPY plugins/ /etc/terte/plugins/bundled/
# Stub dirs so plugin-init can iterate them even when not bind-mounted
RUN mkdir -p /etc/terte/plugins/global

WORKDIR /workspace

# ── Pi (last layer — busts cache only when PI_VERSION changes) ────────────────
# Version is resolved at build time by `make build` querying the npm registry.
# To pin a specific release: make build PI_VERSION=0.74.0
ARG PI_VERSION=latest
RUN npm install -g @earendil-works/pi-coding-agent@${PI_VERSION}
LABEL pi.version="${PI_VERSION}"

CMD ["terte-init"]
