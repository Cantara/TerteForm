# ── orb-pi / llm-manager/Makefile ─────────────────────────────────────────────
# Manages local LLM download, serving, and lifecycle on the Mac host.
# Run from the repo root via  `make <target>`  or directly from this directory.
#
# Usage:  make llm-start MODEL=unsloth-gemma-4-E4B-it-MLX-8bit
# ─────────────────────────────────────────────────────────────────────────────
SHELL := /bin/bash
LLM   := ./llm.sh

.PHONY: llm-list llm-download llm-start llm-stop llm-restart \
        llm-health llm-status llm-remove llm-logs help

# ── Help ──────────────────────────────────────────────────────────────────────

help: ## Show this help
	@awk ' \
	  /^##@/ { \
	    printf "\n\033[1;33m%s\033[0m\n", substr($$0, 5); next \
	  } \
	  /^[a-zA-Z_-]+:.*##/ { \
	    split($$0, a, ":.*##"); \
	    printf "  \033[36m%-18s\033[0m %s\n", a[1], substr($$0, index($$0, "##")+2) \
	  } \
	' $(MAKEFILE_LIST)
	@echo ""

##@ Local LLM  (MODEL=<id>  e.g. make llm-start MODEL=unsloth-gemma-4-E4B-it-MLX-8bit)

llm-list: ## Show all models in registry with download + running status
	@bash $(LLM) list

llm-download: ## Download a model from HuggingFace, then run its fix script if any
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-download MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) download $(MODEL)

llm-start: ## Start a model server in the background
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-start MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) start $(MODEL)

llm-stop: ## Stop a running model server
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-stop MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) stop $(MODEL)

llm-restart: ## Restart a model server
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-restart MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) restart $(MODEL)

llm-health: ## Check if a model server is responding on its port
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-health MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) health $(MODEL)

llm-status: ## Show full status for a model (path, port, running, disk usage)
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-status MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) status $(MODEL)

llm-logs: ## Tail the live log of a running model server
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-logs MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) logs $(MODEL)

llm-remove: ## Delete a downloaded model from disk (prompts for confirmation)
	@[ -n "$(MODEL)" ] || { echo "Usage: make llm-remove MODEL=<id>  (see: make llm-list)"; exit 1; }
	@bash $(LLM) remove $(MODEL)
