#!/bin/bash
# ── terteform / docker/plugin-init.sh ─────────────────────────────────────────
# Probes external services declared as plugin manifests and injects their config
# into pi at container startup. Plugins with failed health checks are skipped.
#
# Discovery tiers (later overrides earlier):
#   1. Bundled   — /etc/terte/plugins/bundled/  (baked into image)
#   2. Global    — /etc/terte/plugins/global/   (bind-mounted from ~/.terte/plugins/)
#   3. Project   — /workspace/.terte/plugins/   (project-specific)
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# Plugin discovery - check each tier in order
PLUGIN_DIRS=(
  "/etc/terte/plugins/bundled"
  "/etc/terte/plugins/global"
  "/workspace/.terte/plugins"
)

# TODO: Implement plugin loading and health checking
# For now, this is a stub that allows the container to build and run

exit 0
