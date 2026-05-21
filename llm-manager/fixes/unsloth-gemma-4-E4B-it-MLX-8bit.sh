#!/usr/bin/env bash
# ── orb-pi / llm/fixes/unsloth-gemma-4-E4B-it-MLX-8bit.sh ───────────────────
# Fix: the Unsloth Gemma 4 MLX 8-bit release ships with an empty chat_template
# field in tokenizer_config.json, while the correct template sits alongside it
# in chat_template.jinja. mlx_lm.server falls back to a generic template and
# produces garbled / incorrectly-formatted prompts without this fix.
#
# This script reads chat_template.jinja and injects its content into
# tokenizer_config.json so mlx_lm.server picks it up automatically.
#
# Called automatically by llm.sh after download with MODEL_DIR as $1.
# Safe to re-run — it checks whether the template is already populated.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

MODEL_DIR="${1:?Usage: $0 <model-dir>}"
TOKENIZER_CONFIG="${MODEL_DIR}/tokenizer_config.json"
CHAT_TEMPLATE_FILE="${MODEL_DIR}/chat_template.jinja"

[[ -f "$TOKENIZER_CONFIG"   ]] || { echo "❌  Not found: ${TOKENIZER_CONFIG}";   exit 1; }
[[ -f "$CHAT_TEMPLATE_FILE" ]] || { echo "❌  Not found: ${CHAT_TEMPLATE_FILE}"; exit 1; }

# Check whether the template is already populated
existing="$(python3 -c "
import json
with open('${TOKENIZER_CONFIG}') as f:
    d = json.load(f)
print(len(d.get('chat_template', '')))
")"

if [[ "$existing" -gt "10" ]]; then
    echo "ℹ️   chat_template already populated (${existing} chars) — skipping fix."
    exit 0
fi

echo "🔧  Injecting chat_template.jinja into tokenizer_config.json ..."

python3 - "${TOKENIZER_CONFIG}" "${CHAT_TEMPLATE_FILE}" << 'EOF'
import json, sys

config_path   = sys.argv[1]
template_path = sys.argv[2]

with open(config_path) as f:
    config = json.load(f)

with open(template_path) as f:
    template = f.read()

config["chat_template"] = template

with open(config_path, "w") as f:
    json.dump(config, f, indent=2, ensure_ascii=False)
    f.write("\n")

print(f"✅  Injected {len(template)} chars into tokenizer_config.json")
EOF
