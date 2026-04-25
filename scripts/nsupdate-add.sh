#!/usr/bin/env bash
# nsupdate-add.sh — add or update an A record and its PTR via TSIG.
# Usage (inside client container):
#   /scripts/nsupdate-add.sh <hostname> <ip>
# Example:
#   /scripts/nsupdate-add.sh web 172.28.0.20

set -euo pipefail

NAMESERVER="172.28.0.2"
ZONE_FWD="lab.internal"
TSIG_KEY="/etc/bind/conf.d/tsig.key"   # mounted into client via compose

NAME="${1:?Usage: $0 <hostname> <ip>}"
IP="${2:?Usage: $0 <hostname> <ip>}"

# Derive PTR fields from IP
IFS='.' read -r o1 o2 o3 o4 <<< "$IP"
REVERSE_ZONE="${o3}.${o2}.${o1}.in-addr.arpa"
PTR_NAME="${o4}.${REVERSE_ZONE}."

echo "==> Adding A  : ${NAME}.${ZONE_FWD}.  →  ${IP}"
nsupdate -k "$TSIG_KEY" <<EOF
server $NAMESERVER
zone $ZONE_FWD
update delete ${NAME}.${ZONE_FWD}. A
update add    ${NAME}.${ZONE_FWD}. 60 A ${IP}
send
EOF

echo "==> Adding PTR: ${PTR_NAME}  →  ${NAME}.${ZONE_FWD}."
nsupdate -k "$TSIG_KEY" <<EOF
server $NAMESERVER
zone $REVERSE_ZONE
update delete ${PTR_NAME} PTR
update add    ${PTR_NAME} 60 PTR ${NAME}.${ZONE_FWD}.
send
EOF

echo "==> Done. Verifying..."
dig @"$NAMESERVER" "${NAME}.${ZONE_FWD}" A +short
dig @"$NAMESERVER" -x "$IP" +short
