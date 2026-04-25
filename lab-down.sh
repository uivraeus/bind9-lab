#!/usr/bin/env bash
# lab-down.sh — stop and remove containers; optionally wipe volumes.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

WIPE="${1:-}"

if [[ "$WIPE" == "--wipe" ]]; then
    echo "==> Stopping and removing containers + volumes..."
    docker compose -f "$SCRIPT_DIR/compose.yaml" down -v
else
    echo "==> Stopping and removing containers (volumes retained)..."
    docker compose -f "$SCRIPT_DIR/compose.yaml" down
    echo "(Re-run with --wipe to also remove named volumes)"
fi
