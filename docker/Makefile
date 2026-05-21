# ── terteform / docker/Makefile ───────────────────────────────────────────────
# Manages the container image, egress proxy, and terte containers.
# Run from the repo root via `make <target>` or directly from this directory.
#
# Runtime is stored in .runtime (gitignored). It is auto-generated on first use.
# ─────────────────────────────────────────────────────────────────────────────
-include .runtime
DOCKER ?=
SHELL  := /bin/bash

SQUID_COMPOSE := $(DOCKER) compose -f squid/compose.yml -p terteform
NETWORK       := terteform_restricted_net

PI_VERSION ?= $(shell npm view @earendil-works/pi-coding-agent version 2>/dev/null || echo latest)

.PHONY: setup build rebuild link \
        proxy-audit proxy-enforce proxy-domains proxy-logs \
        list stop-all \
        runtime-detect help

help:
	@$(MAKE) -C .. help --no-print-directory

##@ Setup

setup: .runtime build ## First-time setup: build image + create .env + symlink terte onto PATH
	@if [[ ! -f ../.env ]]; then \
	  cp ../.env.example ../.env; \
	  echo "📝  Created .env — fill in your API key(s) before running terte."; \
	else \
	  echo "ℹ️   .env already exists — not overwriting."; \
	fi
	@mkdir -p $(HOME)/bin; \
	TARGET="$(HOME)/bin/terte"; \
	SOURCE="$$(pwd)/terte"; \
	if [[ -e "$$TARGET" && ! -L "$$TARGET" ]]; then \
	  echo "⚠️  $$TARGET exists and is not a symlink — remove it manually first."; \
	  exit 1; \
	fi; \
	ln -sf "$$SOURCE" "$$TARGET"; \
	echo "🔗  Symlinked $$TARGET → $$SOURCE"; \
	echo "✅  Setup complete. Fill in .env, open a new shell, then run 'terte' in any project."

##@ Docker Image

build: .runtime ## Build image — fetches latest pi if newer than cached layer
	@[[ -n "$(DOCKER)" ]] || { $(MAKE) build; exit $$?; }
	@bash runtime-detect.sh --show
	@echo "📦  Pi version: $(PI_VERSION)"
	$(DOCKER) build --build-arg PI_VERSION=$(PI_VERSION) -t terteform:latest -f Dockerfile ..

rebuild: .runtime ## Rebuild image from scratch, no cache
	@[[ -n "$(DOCKER)" ]] || { $(MAKE) rebuild; exit $$?; }
	@bash runtime-detect.sh --show
	@echo "📦  Pi version: $(PI_VERSION)"
	$(DOCKER) build --no-cache --build-arg PI_VERSION=$(PI_VERSION) -t terteform:latest -f Dockerfile ..

##@ Containers

list: ## List all terte containers and their status
	$(DOCKER) ps -a --filter "name=terte_" \
	  --format "table {{.Names}}\t{{.Status}}\t{{.Mounts}}"

stop-all: ## Stop all running terte containers
	@$(DOCKER) ps --filter "name=terte_" --format "{{.Names}}" \
	  | xargs -r $(DOCKER) stop \
	  && echo "✅  All terte containers stopped." || echo "ℹ️  No running terte containers."

##@ Egress Proxy
# See squid/compose.yml and docs/security.md for architecture notes.

proxy-audit: ## AUDIT mode — allow all traffic and log it (discovery)
	@$(DOCKER) network inspect $(NETWORK) &>/dev/null \
	  || $(DOCKER) network create $(NETWORK)
	@$(DOCKER) stop terte_egress_proxy 2>/dev/null || true
	@$(DOCKER) rm   terte_egress_proxy 2>/dev/null || true
	$(DOCKER) run -d \
	  --name terte_egress_proxy \
	  --network $(NETWORK) \
	  --network-alias egress-proxy \
	  -v "$$(pwd)/squid/squid-audit.conf:/etc/squid/squid.conf:ro" \
	  ubuntu/squid:latest
	@echo "📝  Audit mode — all traffic allowed and logged."
	@echo "    make proxy-domains   see what's being contacted"
	@echo "    make proxy-enforce   lock back down when done"

proxy-enforce: ## ENFORCE mode — whitelist only (production)
	@$(DOCKER) network inspect $(NETWORK) &>/dev/null \
	  || $(DOCKER) network create $(NETWORK)
	@$(DOCKER) stop terte_egress_proxy 2>/dev/null || true
	@$(DOCKER) rm   terte_egress_proxy 2>/dev/null || true
	$(SQUID_COMPOSE) up -d egress-proxy
	@echo "✅  Enforce mode — only whitelisted domains allowed."

proxy-domains: ## Print domains seen in audit logs (add to squid/whitelist.txt)
	@echo "🔍  Domains contacted — add relevant ones to squid/whitelist.txt:"
	@echo ""
	@$(DOCKER) logs terte_egress_proxy 2>&1 \
	  | grep -oE '(CONNECT|GET|POST|HEAD) [^ :]+' \
	  | awk '{print $$2}' \
	  | sed 's|https\?://||; s|/.*||; s/:[0-9]*//' \
	  | grep -v '^$$' \
	  | sort -u

proxy-logs: ## Tail live proxy logs
	$(DOCKER) logs -f terte_egress_proxy

# ── Internal ──────────────────────────────────────────────────────────────────

runtime-detect:
	@bash runtime-detect.sh

.runtime:
	@echo "⚙️   No runtime configured — running detection first ..."
	@bash runtime-detect.sh

