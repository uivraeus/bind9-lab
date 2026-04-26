#!/usr/bin/env bash
# tf-env.sh — export Terraform variables from the mounted TSIG key file.
# Usage (inside client container):
#   source /scripts/tf-env.sh

_TSIG_KEY_FILE="${TSIG_KEY_FILE:-/etc/bind/conf.d/tsig.key}"

if [[ ! -f "$_TSIG_KEY_FILE" ]]; then
    echo "tf-env: key file not found: $_TSIG_KEY_FILE" >&2
    return 1
fi

TF_VAR_dns_key_secret="$(awk '/secret/ { gsub(/[";"]/, "", $2); print $2 }' "$_TSIG_KEY_FILE")"
if [[ -z "$TF_VAR_dns_key_secret" ]]; then
    echo "tf-env: could not parse secret from $_TSIG_KEY_FILE" >&2
    return 1
fi
export TF_VAR_dns_key_secret
echo "tf-env: TF_VAR_dns_key_secret set from $_TSIG_KEY_FILE"
