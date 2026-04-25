#!/usr/bin/env bash
# gen-keys.sh — generate TSIG and rndc key files for the lab.
# Run once from the project root before 'docker compose up'.
# Output files are in .gitignore and must NOT be committed.
#
# Prerequisites: docker, openssl  (no host bind9/bind9utils required)

set -euo pipefail

# Load BIND9_IMAGE (and any other vars) from the project-root .env file.
# Docker Compose reads the same file automatically.
ENV_FILE="$(cd "$(dirname "$0")/.." && pwd)/.env"
# shellcheck source=../.env
[[ -f "$ENV_FILE" ]] && source "$ENV_FILE"

if [[ -z "${BIND9_IMAGE:-}" ]]; then
    echo "ERROR: BIND9_IMAGE not set. Check .env in the project root."
    exit 1
fi

CONF_DIR="$(cd "$(dirname "$0")/.." && pwd)/config"

if ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: 'docker' not found in PATH."
    exit 1
fi
if ! command -v openssl >/dev/null 2>&1; then
    echo "ERROR: 'openssl' not found in PATH."
    exit 1
fi

# ── TSIG key ────────────────────────────────────────────────────────────────
# tsig-keygen is not shipped in the rock image; generate an equivalent key
# block with openssl rand + shell heredoc (same format, same algorithm).
TSIG_FILE="$CONF_DIR/tsig.key"
if [[ -f "$TSIG_FILE" ]]; then
    echo "TSIG key already exists: $TSIG_FILE  (skipping)"
else
    SECRET="$(openssl rand -base64 32)"
    cat > "$TSIG_FILE" <<EOF
key "tsig-update-key" {
    algorithm hmac-sha256;
    secret "$SECRET";
};
EOF
    echo "Generated: $TSIG_FILE"
fi
# Bind reads this file as an unprivileged user inside the container.
# Use world-readable mode for host bind mounts where UID/GID do not match.
chmod 644 "$TSIG_FILE"

# ── rndc key ─────────────────────────────────────────────────────────────────
RNDC_KEY_FILE="$CONF_DIR/rndc.key"
RNDC_CONF_FILE="$CONF_DIR/rndc.conf"
if [[ -s "$RNDC_KEY_FILE" ]]; then
    echo "rndc key already exists: $RNDC_KEY_FILE  (skipping)"
else
    # rndc-confgen -a writes a named-compatible key block to the -c path.
    # Mount CONF_DIR at /conf so the container can write the output file.
    # --user ensures the file is owned by the current host user.
    docker run --rm \
        --user "$(id -u):$(id -g)" \
        -v "$CONF_DIR:/conf" \
        --entrypoint /usr/sbin/rndc-confgen \
        "$BIND9_IMAGE" \
        -a -A hmac-sha256 -k rndc-key -c /conf/rndc.key >/dev/null 2>&1

    # Write a minimal rndc.conf that references the same key
    cat > "$RNDC_CONF_FILE" <<RNDC
options {
    default-server 127.0.0.1;
    default-port   953;
    default-key    "rndc-key";
};
RNDC
    # Append the key block so rndc.conf is self-contained.
    cat "$RNDC_KEY_FILE" >> "$RNDC_CONF_FILE"

    echo "Generated: $RNDC_KEY_FILE"
    echo "Generated: $RNDC_CONF_FILE"
fi
chmod 644 "$RNDC_KEY_FILE" "$RNDC_CONF_FILE"

echo "Done. Keys are in $CONF_DIR — never commit them."
