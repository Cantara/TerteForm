# ── terteform / Makefile (root) ───────────────────────────────────────────────
# Run `make help` for an overview. All targets delegate to sub-makefiles.
# You can also cd into docker/ or llm-manager/ and run make directly.
# ─────────────────────────────────────────────────────────────────────────────
SHELL := /bin/bash

.PHONY: help \
        setup build rebuild \
        proxy-audit proxy-enforce proxy-domains proxy-logs \
        list stop-all runtime-detect \
        llm-list llm-download llm-start llm-stop llm-restart \
        llm-health llm-status llm-remove llm-logs

help:
	@printf "\n"
	@printf "  \033[1mSetup\033[0m\n"
	@printf "    setup          First-time: build image + symlink terte onto PATH\n"
	@printf "    build          Update image after initial setup (new pi version etc.)\n"
	@printf "    rebuild        Full no-cache rebuild\n"
	@printf "\n"
	@printf "  \033[1mContainers\033[0m\n"
	@printf "    list           List all terte containers\n"
	@printf "    stop-all       Stop all running terte containers\n"
	@printf "\n"
	@printf "  \033[1mEgress proxy\033[0m\n"
	@printf "    proxy-audit    Allow all traffic + log it  (discovery mode)\n"
	@printf "    proxy-enforce  Whitelist only              (production mode)\n"
	@printf "    proxy-domains  Print domains seen in audit logs\n"
	@printf "    proxy-logs     Tail live proxy logs\n"
	@printf "\n"
	@printf "  \033[1mLocal LLM\033[0m\n"
	@printf "    llm-list       Show registered models + status\n"
	@printf "    llm-download   Download model  (MODEL=<id>)\n"
	@printf "    llm-start      Start server    (MODEL=<id>)\n"
	@printf "    llm-stop       Stop server     (MODEL=<id>)\n"
	@printf "    llm-restart    Restart server  (MODEL=<id>)\n"
	@printf "    llm-logs       Tail server log (MODEL=<id>)\n"
	@printf "\n"

# ── Docker ────────────────────────────────────────────────────────────────────
runtime-detect: ; @$(MAKE) -C docker runtime-detect --no-print-directory
setup:          ; @$(MAKE) -C docker setup          --no-print-directory
build:          ; @$(MAKE) -C docker build          --no-print-directory
rebuild:        ; @$(MAKE) -C docker rebuild        --no-print-directory
list:           ; @$(MAKE) -C docker list           --no-print-directory
stop-all:       ; @$(MAKE) -C docker stop-all       --no-print-directory
proxy-audit:    ; @$(MAKE) -C docker proxy-audit    --no-print-directory
proxy-enforce:  ; @$(MAKE) -C docker proxy-enforce  --no-print-directory
proxy-domains:  ; @$(MAKE) -C docker proxy-domains  --no-print-directory
proxy-logs:     ; @$(MAKE) -C docker proxy-logs     --no-print-directory

# ── LLM ──────────────────────────────────────────────────────────────────────
llm-list:     ; @$(MAKE) -C llm-manager llm-list                     --no-print-directory
llm-download: ; @$(MAKE) -C llm-manager llm-download MODEL=$(MODEL)  --no-print-directory
llm-start:    ; @$(MAKE) -C llm-manager llm-start    MODEL=$(MODEL)  --no-print-directory
llm-stop:     ; @$(MAKE) -C llm-manager llm-stop     MODEL=$(MODEL)  --no-print-directory
llm-restart:  ; @$(MAKE) -C llm-manager llm-restart  MODEL=$(MODEL)  --no-print-directory
llm-health:   ; @$(MAKE) -C llm-manager llm-health   MODEL=$(MODEL)  --no-print-directory
llm-status:   ; @$(MAKE) -C llm-manager llm-status   MODEL=$(MODEL)  --no-print-directory
llm-logs:     ; @$(MAKE) -C llm-manager llm-logs     MODEL=$(MODEL)  --no-print-directory
llm-remove:   ; @$(MAKE) -C llm-manager llm-remove   MODEL=$(MODEL)  --no-print-directory
