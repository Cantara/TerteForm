#!/bin/bash
# ── terteform / terte-init.sh ─────────────────────────────────────────────────
# Runs inside the container via `docker exec`. Sets up the session context
# and starts pi. Returns to the Mac terminal when pi exits.
# TERTE_PROJECT is passed in as an env var by the `terte` launcher.
# ─────────────────────────────────────────────────────────────────────────────

PROJECT="${TERTE_PROJECT:-workspace}"

# Set terminal/tab title immediately (works in iTerm2, Terminal.app, xterm)
echo -ne "\033]0;${PROJECT}\a"

# Banner — always visible regardless of terminal title support
printf "\n  📂  %s\n\n" "${PROJECT}"

# ── Plugin initialisation ────────────────────────────────────────────────────
# Probes external services (MCP servers, LLM providers, …) declared as plugin
# manifests and injects their config into pi.  Unhealthy plugins are skipped
# with a warning — this step never fails the container startup.
# See docs/plugins.md for the plugin format and discovery rules.
if command -v plugin-init &>/dev/null; then
  plugin-init
fi

# Start pi; return to Mac when it exits
pi
