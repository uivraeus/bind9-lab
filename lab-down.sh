#!/usr/bin/env bash
# lab-down.sh — stop and remove containers and volumes.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "==> Stopping and removing containers + volumes..."
docker compose -f "$SCRIPT_DIR/compose.yaml" down -v
