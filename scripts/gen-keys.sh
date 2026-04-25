#!/usr/bin/env bash
# gen-keys.sh — generate TSIG and rndc key files for the lab.
# Run once from the project root before 'docker compose up'.
# Output files are in .gitignore and must NOT be committed.

set -euo pipefail

CONF_DIR="$(cd "$(dirname "$0")/.." && pwd)/config"

need() {
    command -v "$1" >/dev/null 2>&1 || { echo "ERROR: '$1' not found. Install bind9utils."; exit 1; }
}
need tsig-keygen
need rndc-confgen

# ── TSIG key ────────────────────────────────────────────────────────────────
TSIG_FILE="$CONF_DIR/tsig.key"
if [[ -f "$TSIG_FILE" ]]; then
    echo "TSIG key already exists: $TSIG_FILE  (skipping)"
else
    tsig-keygen -a hmac-sha256 tsig-update-key > "$TSIG_FILE"
    chmod 640 "$TSIG_FILE"
    echo "Generated: $TSIG_FILE"
fi

# ── rndc key ─────────────────────────────────────────────────────────────────
RNDC_KEY_FILE="$CONF_DIR/rndc.key"
RNDC_CONF_FILE="$CONF_DIR/rndc.conf"
if [[ -f "$RNDC_KEY_FILE" ]]; then
    echo "rndc key already exists: $RNDC_KEY_FILE  (skipping)"
else
    # rndc-confgen emits a full rndc.conf plus commented-out named.conf stanza;
    # split them here for cleanliness.
    FULL="$(rndc-confgen -a -A hmac-sha256 -k rndc-key -c /dev/stdout 2>/dev/null || true)"

    # Extract the key{} block for named.conf inclusion
    awk '/^key "rndc-key"/,/^};$/' <<< "$FULL" > "$RNDC_KEY_FILE"
    chmod 640 "$RNDC_KEY_FILE"

    # Write a minimal rndc.conf that references the same key
    cat > "$RNDC_CONF_FILE" <<RNDC
options {
    default-server 127.0.0.1;
    default-port   953;
    default-key    "rndc-key";
};
RNDC
    # Append the key block so rndc.conf is self-contained
    cat "$RNDC_KEY_FILE" >> "$RNDC_CONF_FILE"
    chmod 640 "$RNDC_CONF_FILE"

    echo "Generated: $RNDC_KEY_FILE"
    echo "Generated: $RNDC_CONF_FILE"
fi

echo "Done. Keys are in $CONF_DIR — never commit them."
