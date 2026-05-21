#!/usr/bin/env bash
# push-all.sh — push main to all remotes (GitHub: main, Aurora: master)
set -euo pipefail
echo "→ Pushing to origin (GitHub: main)..."
git push origin main
echo "→ Pushing to aurora (Aurora: master)..."
git push aurora main:master
echo "✅  All remotes up to date."
