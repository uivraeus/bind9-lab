#!/usr/bin/env bash
# lab-up.sh — generate keys (if needed) then bring the lab up.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "==> Generating key material (idempotent)..."
"$SCRIPT_DIR/scripts/gen-keys.sh"

echo "==> Starting lab..."
GID=$(id -g)
export UID GID
docker compose -f "$SCRIPT_DIR/compose.yaml" up -d

echo ""
echo "Key files are auto-generated if missing (idempotent)."
echo "Lab is up. Useful commands:"
echo "  docker compose logs -f ns1"
echo "  docker exec -it client bash"
echo "  docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf status"
