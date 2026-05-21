#!/usr/bin/env bash
# ── orb-pi / llm/llm.sh ───────────────────────────────────────────────────────
# Lifecycle manager for local LLMs defined in llm/models.conf.
#
# Usage:
#   ./llm/llm.sh list
#   ./llm/llm.sh download  <id>
#   ./llm/llm.sh start     <id>
#   ./llm/llm.sh stop      <id>
#   ./llm/llm.sh restart   <id>
#   ./llm/llm.sh health    <id>
#   ./llm/llm.sh status    <id>
#   ./llm/llm.sh remove    <id>
#   ./llm/llm.sh logs      <id>
#
# Called via Makefile targets:  make llm-<verb> [MODEL=<id>]
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
CONF="${SCRIPT_DIR}/models.conf"
MODELS_DIR="${SCRIPT_DIR}/models"
FIXES_DIR="${SCRIPT_DIR}/fixes"

MLX_SERVER="/opt/homebrew/opt/mlx-lm/bin/mlx_lm.server"
LLAMA_SERVER="/opt/homebrew/bin/llama-server"

# ── Helpers ───────────────────────────────────────────────────────────────────

pid_file()  { echo "/tmp/orb-pi-llm-${1}.pid"; }
log_file()  { echo "/tmp/orb-pi-llm-${1}.log"; }

die()  { echo "❌  $*" >&2; exit 1; }
info() { echo "ℹ️   $*"; }
ok()   { echo "✅  $*"; }

# Parse one model's fields from models.conf
# Sets: MODEL_TYPE, MODEL_HF_REPO, MODEL_PORT, MODEL_EXTRA
load_model() {
    local id="$1"
    local line
    line="$(grep -E "^${id}[[:space:]]" "${CONF}" | grep -v '^#' | head -1)" || true
    [[ -z "$line" ]] && die "Model '${id}' not found in models.conf"
    read -r _ MODEL_TYPE MODEL_HF_REPO MODEL_PORT MODEL_EXTRA <<< "$line"
    MODEL_DIR="${MODELS_DIR}/${id}"
}

is_downloaded() {
    local id="$1"
    [[ -d "${MODELS_DIR}/${id}" ]] && [[ -n "$(ls -A "${MODELS_DIR}/${id}" 2>/dev/null)" ]]
}

is_running() {
    local id="$1"
    local pid_f
    pid_f="$(pid_file "$id")"
    [[ -f "$pid_f" ]] && kill -0 "$(cat "$pid_f")" 2>/dev/null
}

# ── Commands ──────────────────────────────────────────────────────────────────

cmd_list() {
    printf "\n%-40s %-6s %-6s %-6s %s\n" "ID" "TYPE" "PORT" "DL?" "RUNNING?"
    printf "%s\n" "──────────────────────────────────────────────────────────────────"
    while IFS= read -r line; do
        [[ "$line" =~ ^#.*$ || -z "$line" ]] && continue
        read -r id type _ port _ <<< "$line"
        local dl="no"
        local run="no"
        is_downloaded "$id" && dl="yes"
        is_running "$id"    && run="yes (PID $(cat "$(pid_file "$id")"))"
        printf "%-40s %-6s %-6s %-6s %s\n" "$id" "$type" "$port" "$dl" "$run"
    done < "${CONF}"
    echo ""
}

cmd_download() {
    local id="$1"
    load_model "$id"

    if is_downloaded "$id"; then
        info "Model '${id}' already downloaded at ${MODEL_DIR}. Use 'remove' first to re-download."
        exit 0
    fi

    mkdir -p "${MODEL_DIR}"

    local HF_CLI
    HF_CLI="$(command -v hf 2>/dev/null || command -v huggingface-cli 2>/dev/null)"
    [[ -n "$HF_CLI" ]] || die "Neither 'hf' nor 'huggingface-cli' found. Install with: pip install huggingface_hub[cli]"

    case "$MODEL_TYPE" in
        mlx)
            info "Downloading MLX model '${id}' from HuggingFace (${MODEL_HF_REPO}) ..."
            "$HF_CLI" download "${MODEL_HF_REPO}" \
                --local-dir "${MODEL_DIR}"
            ;;
        gguf)
            [[ "$MODEL_EXTRA" == "-" ]] && die "GGUF model '${id}' has no filename set in models.conf (extra column)."
            info "Downloading GGUF file '${MODEL_EXTRA}' from '${MODEL_HF_REPO}' ..."
            "$HF_CLI" download "${MODEL_HF_REPO}" "${MODEL_EXTRA}" \
                --local-dir "${MODEL_DIR}"
            ;;
        *)
            die "Unknown model type '${MODEL_TYPE}' for '${id}'"
            ;;
    esac

    ok "Downloaded '${id}' to ${MODEL_DIR}"

    # Run fix script if one exists for this model
    local fix_script="${FIXES_DIR}/${id}.sh"
    if [[ -f "$fix_script" ]]; then
        info "Running fix script: ${fix_script}"
        bash "$fix_script" "${MODEL_DIR}"
        ok "Fix script completed."
    fi
}

cmd_start() {
    local id="$1"
    load_model "$id"

    is_downloaded "$id" || die "Model '${id}' is not downloaded. Run: make llm-download MODEL=${id}"
    is_running "$id"    && { info "Model '${id}' is already running (PID $(cat "$(pid_file "$id")"))."; exit 0; }

    local log
    log="$(log_file "$id")"

    info "Starting '${id}' on port ${MODEL_PORT} ..."

    case "$MODEL_TYPE" in
        mlx)
            [[ -x "$MLX_SERVER" ]] || die "mlx_lm.server not found at ${MLX_SERVER}. Install with: brew install mlx-lm"
            nohup "$MLX_SERVER" \
                --model "${MODEL_DIR}" \
                --port  "${MODEL_PORT}" \
                > "$log" 2>&1 &
            ;;
        gguf)
            [[ -x "$LLAMA_SERVER" ]] || die "llama-server not found at ${LLAMA_SERVER}. Install with: brew install llama.cpp"
            local gguf_file="${MODEL_DIR}/${MODEL_EXTRA}"
            [[ -f "$gguf_file" ]] || die "GGUF file not found: ${gguf_file}"
            nohup "$LLAMA_SERVER" \
                --model "$gguf_file" \
                --port  "${MODEL_PORT}" \
                > "$log" 2>&1 &
            ;;
        *)
            die "Unknown model type '${MODEL_TYPE}'"
            ;;
    esac

    echo $! > "$(pid_file "$id")"
    ok "Started '${id}' (PID $!). Logs: ${log}"
    info "Waiting for server to be ready (model load can take up to 60s) ..."
    local deadline=$(( $(date +%s) + 60 ))
    while [[ $(date +%s) -lt $deadline ]]; do
        if curl -sf "http://localhost:${MODEL_PORT}/v1/models" > /dev/null 2>&1; then
            ok "'${id}' is ready on port ${MODEL_PORT}."
            return 0
        fi
        sleep 2
    done
    echo "⚠️  Server did not respond within 60s — still loading? Check: make llm-logs MODEL=${id}"
}

cmd_stop() {
    local id="$1"
    local pid_f
    pid_f="$(pid_file "$id")"

    if ! is_running "$id"; then
        info "Model '${id}' is not running."
        [[ -f "$pid_f" ]] && rm "$pid_f"
        exit 0
    fi

    local pid
    pid="$(cat "$pid_f")"
    info "Stopping '${id}' (PID ${pid}) ..."
    kill "$pid"
    rm "$pid_f"
    ok "Stopped '${id}'."
}

cmd_restart() {
    local id="$1"
    is_running "$id" && cmd_stop "$id"
    cmd_start "$id"
}

cmd_health() {
    local id="$1"
    load_model "$id"

    is_running "$id" || { info "Model '${id}' is not running."; return 1; }

    local response
    response="$(curl -sf "http://localhost:${MODEL_PORT}/v1/models" 2>&1)" || {
        echo "❌  '${id}' not responding on port ${MODEL_PORT}."
        return 1
    }
    ok "'${id}' is healthy on port ${MODEL_PORT}."
    echo "$response" | python3 -m json.tool 2>/dev/null || echo "$response"
}

cmd_status() {
    local id="$1"
    load_model "$id"

    echo ""
    echo "  Model : ${id}"
    echo "  Type  : ${MODEL_TYPE}"
    echo "  Repo  : ${MODEL_HF_REPO}"
    echo "  Port  : ${MODEL_PORT}"
    echo "  Dir   : ${MODEL_DIR}"

    is_downloaded "$id" \
        && echo "  Downloaded : yes ($(du -sh "${MODEL_DIR}" 2>/dev/null | cut -f1))" \
        || echo "  Downloaded : no"

    if is_running "$id"; then
        echo "  Running    : yes (PID $(cat "$(pid_file "$id")"))"
        echo "  Log        : $(log_file "$id")"
    else
        echo "  Running    : no"
    fi
    echo ""
}

cmd_remove() {
    local id="$1"
    is_running "$id" && die "Model '${id}' is running — stop it first: make llm-stop MODEL=${id}"
    is_downloaded "$id" || { info "Model '${id}' is not downloaded."; exit 0; }
    read -rp "⚠️  Delete ${MODELS_DIR}/${id}? This cannot be undone. [y/N] " confirm
    [[ "$confirm" == [yY] ]] || exit 0
    rm -rf "${MODELS_DIR:?}/${id}"
    ok "Removed '${id}'."
}

cmd_logs() {
    local id="$1"
    local log
    log="$(log_file "$id")"
    [[ -f "$log" ]] || die "No log file found for '${id}' at ${log}."
    tail -f "$log"
}

# ── Dispatch ──────────────────────────────────────────────────────────────────

COMMAND="${1:-list}"
MODEL="${2:-}"

case "$COMMAND" in
    list)                      cmd_list ;;
    download|start|stop|restart|health|status|remove|logs)
        [[ -z "$MODEL" ]] && die "Usage: llm.sh ${COMMAND} <model-id>   (see 'list' for ids)"
        "cmd_${COMMAND}" "$MODEL"
        ;;
    *)
        die "Unknown command '${COMMAND}'. Valid: list download start stop restart health status remove logs"
        ;;
esac
