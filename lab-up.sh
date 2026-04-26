#!/usr/bin/env bash
# lab-up.sh — generate keys (if needed) then bring the lab up.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ -z "${BIND9_IMAGE:-}" && -f "$SCRIPT_DIR/.env" ]]; then
	BIND9_IMAGE="$(grep -E '^BIND9_IMAGE=' "$SCRIPT_DIR/.env" | tail -n1 | cut -d= -f2-)"
fi
if [[ -z "${BIND9_IMAGE:-}" ]]; then
	echo "ERROR: BIND9_IMAGE is not set (env or .env)."
	exit 1
fi

resolve_bind_ids() {
	local cid ids

	cid="$(docker create "$BIND9_IMAGE")"
	ids="$(docker cp "$cid":/etc/passwd - | tar -xO passwd | awk -F: '$1=="bind" {print $3 ":" $4; exit}')"

	docker rm "$cid" >/dev/null

	TARGET_UID="${ids%%:*}"
	TARGET_GID="${ids##*:}"

	if [[ -z "$TARGET_UID" || -z "$TARGET_GID" || "$TARGET_UID" == "$ids" ]]; then
		echo "ERROR: Could not resolve bind UID/GID from $BIND9_IMAGE"
		exit 1
	fi
	export TARGET_UID TARGET_GID
}

echo "==> Resolving bind UID/GID from $BIND9_IMAGE..."
resolve_bind_ids
echo "    bind UID:GID = $TARGET_UID:$TARGET_GID"

echo "==> Generating key material (idempotent)..."
"$SCRIPT_DIR/scripts/gen-keys.sh"

echo "==> Starting lab..."
docker compose -f "$SCRIPT_DIR/compose.yaml" up -d

echo ""
echo "Key files are auto-generated if missing (idempotent)."
echo "Lab is up. Useful commands:"
echo "  docker compose logs -f ns1"
echo "  docker exec -it client bash"
echo "  docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf status"
