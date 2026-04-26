#!/usr/bin/env bash
# nsupdate-del.sh — remove an A record and its PTR via TSIG.
# Usage (inside client container):
#   /scripts/nsupdate-del.sh <hostname> <ip>

set -euo pipefail

NAMESERVER="172.28.0.2"
ZONE_FWD="lab.internal"
TSIG_KEY="/etc/bind/conf.d/tsig.key"

NAME="${1:?Usage: $0 <hostname> <ip>}"
IP="${2:?Usage: $0 <hostname> <ip>}"

IFS='.' read -r o1 o2 o3 o4 <<< "$IP"
REVERSE_ZONE="${o3}.${o2}.${o1}.in-addr.arpa"
PTR_NAME="${o4}.${REVERSE_ZONE}."

echo "==> Removing A  : ${NAME}.${ZONE_FWD}.  →  ${IP}"
nsupdate -k "$TSIG_KEY" <<EOF
server $NAMESERVER
zone $ZONE_FWD
update delete ${NAME}.${ZONE_FWD}. A ${IP}
send
EOF

echo "==> Removing PTR: ${PTR_NAME}"
nsupdate -k "$TSIG_KEY" <<EOF
server $NAMESERVER
zone $REVERSE_ZONE
update delete ${PTR_NAME} PTR
send
EOF

echo "==> Done."
