#!/usr/bin/env bash
# gen-keys.sh — generate TSIG and rndc key files for the lab.
# Run once from the project root before 'docker compose up'.
# Output files are in .gitignore and must NOT be committed.

set -euo pipefail

CONF_DIR="$(cd "$(dirname "$0")/.." && pwd)/config"
if ! command -v tsig-keygen >/dev/null 2>&1; then
    echo "ERROR: 'tsig-keygen' not found. Install package 'bind9'."
    exit 1
fi
if ! command -v rndc-confgen >/dev/null 2>&1; then
    echo "ERROR: 'rndc-confgen' not found. Install package 'bind9utils'."
    exit 1
fi

# ── TSIG key ────────────────────────────────────────────────────────────────
TSIG_FILE="$CONF_DIR/tsig.key"
if [[ -f "$TSIG_FILE" ]]; then
    echo "TSIG key already exists: $TSIG_FILE  (skipping)"
else
    tsig-keygen -a hmac-sha256 tsig-update-key > "$TSIG_FILE"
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
    # Write the named-compatible key block directly.
    rndc-confgen -a -A hmac-sha256 -k rndc-key -c "$RNDC_KEY_FILE" >/dev/null 2>&1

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
