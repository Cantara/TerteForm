#!/usr/bin/env bash
# ── terteform / docker/runtime-detect.sh ──────────────────────────────────────
# Probes for available container runtimes, lets you pick if there are multiple,
# and writes docker/.runtime (gitignored).
#
# Run directly or via:  make runtime-detect   (from repo root or docker/)
# Delete docker/.runtime and re-run to switch runtimes.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${SCRIPT_DIR}/.runtime"

# ── --show: print the current runtime (called by make build/rebuild) ──────────
if [[ "${1:-}" == "--show" ]]; then
  if [[ -f "$CONFIG" ]]; then
    DOCKER=$(grep ^DOCKER= "$CONFIG" | cut -d= -f2-)
    echo "🐳  Runtime: $DOCKER"
  else
    echo "⚠️   No runtime configured — run: make runtime-detect"
  fi
  exit 0
fi

# ── Candidate binaries, in preference order ───────────────────────────────────
CANDIDATES=(
  "${HOME}/.orbstack/bin/docker"   # OrbStack
  "/opt/homebrew/bin/docker"       # Homebrew docker CLI / Docker Desktop
  "/usr/local/bin/docker"          # Docker Desktop (Intel path)
  "/opt/homebrew/bin/podman"       # Homebrew Podman
  "/usr/local/bin/podman"          # Podman (Intel path)
)

# Also pick up anything on PATH (dedup handles overlaps)
for _cmd in docker podman; do
  _found="$(command -v "$_cmd" 2>/dev/null || true)"
  [[ -n "$_found" ]] && CANDIDATES+=("$_found")
done

# ── Probe each candidate ──────────────────────────────────────────────────────
seen_binaries=()
working=()
labels=()

for bin in "${CANDIDATES[@]}"; do
  [[ -z "$bin" || ! -x "$bin" ]] && continue

  # Resolve symlinks so we don't list the same binary twice
  real="$(cd "$(dirname "$bin")" && pwd -P)/$(basename "$bin")"

  # Check if already seen (bash 3.2 compatible)
  already_seen=0
  if [[ ${#seen_binaries[@]} -gt 0 ]]; then
    for seen in "${seen_binaries[@]}"; do
      [[ "$seen" == "$real" ]] && { already_seen=1; break; }
    done
  fi
  [[ $already_seen -eq 1 ]] && continue
  seen_binaries+=("$real")

  if "$bin" version &>/dev/null 2>&1; then
    working+=("$bin")
    label="$bin"
    case "$bin" in
      *orbstack*)              label="$bin  [OrbStack]" ;;
      /opt/homebrew/*docker*)  label="$bin  [Homebrew docker]" ;;
      /opt/homebrew/*podman*)  label="$bin  [Homebrew Podman]" ;;
      /usr/local/*docker*)     label="$bin  [Docker Desktop]" ;;
      *podman*)                label="$bin  [Podman]" ;;
      *docker*)                label="$bin  [docker]" ;;
    esac
    labels+=("$label")
    echo "  ✔  $label"
  else
    echo "  ✘  $bin  (found but \`version\` failed)"
  fi
done

echo ""

# ── Pick one ──────────────────────────────────────────────────────────────────
if [[ ${#working[@]} -eq 0 ]]; then
  echo "❌  No working container runtime found."
  echo "    Install OrbStack (orbstack.dev) or Podman (brew install podman)."
  exit 1

elif [[ ${#working[@]} -eq 1 ]]; then
  CHOSEN="${working[0]}"
  echo "✅  One runtime found — using it automatically."

else
  echo "Multiple runtimes found. Which one should terteform use?"
  echo ""
  for i in "${!working[@]}"; do
    echo "  $((i+1)))  ${labels[$i]}"
  done
  echo ""
  while true; do
    read -rp "Enter number [1-${#working[@]}]: " _choice
    if [[ "$_choice" =~ ^[0-9]+$ ]] && (( _choice >= 1 && _choice <= ${#working[@]} )); then
      CHOSEN="${working[$(( _choice - 1 ))]}"
      break
    fi
    echo "  ⚠️   Please enter a number between 1 and ${#working[@]}."
  done
fi

# ── Write config ──────────────────────────────────────────────────────────────
printf '# terteform runtime config\n# Edit the path freely, or delete this file and run `make runtime-detect` to rediscover.\nDOCKER=%s\n' "$CHOSEN" > "$CONFIG"

echo ""
echo "💾  Written to docker/.runtime (gitignored):"
echo "      DOCKER=$CHOSEN"
echo ""
echo "    To switch runtimes: delete docker/.runtime, then run \`make runtime-detect\`."
