#!/usr/bin/env bash
# verify.sh - run all lab health checks.
# Must be run from the project root after 'lab-up.sh'.
set -euo pipefail

NS="172.28.0.2"
PASS=0
FAIL=0

ok()   { echo "  [PASS] $*"; ((++PASS)); }
fail() { echo "  [FAIL] $*"; ((++FAIL)); }
hdr()  { echo; echo "-- $* --"; }

wait_for_client_dns_tools() {
    local timeout_s=120
    local elapsed=0

    hdr "client readiness"
    while (( elapsed < timeout_s )); do
        if docker exec client sh -lc 'command -v dig >/dev/null 2>&1 && command -v nsupdate >/dev/null 2>&1'; then
            ok "client dns tools ready (dig/nsupdate)"
            return 0
        fi
        sleep 1
        ((elapsed+=1))
    done

    fail "client dns tools not ready after ${timeout_s}s"
    return 1
}

wait_for_client_dns_tools || {
    echo
    echo "??????????????????????????????????"
    echo "  Results: ${PASS} passed, ${FAIL} failed"
    echo "??????????????????????????????????"
    exit 1
}

# -- 1. named-checkconf -------------------------------------------------------
hdr "named-checkconf"
if docker exec ns1 named-checkconf /etc/bind/named.conf 2>&1; then
    ok "named-checkconf clean"
else
    fail "named-checkconf reported errors"
fi

# -- 2. named-checkzone -------------------------------------------------------
hdr "named-checkzone"
if docker exec ns1 named-checkzone lab.internal /etc/bind/zones/db.lab.internal 2>&1 | grep -q "OK"; then
    ok "zone lab.internal"
else
    fail "zone lab.internal"
fi
if docker exec ns1 named-checkzone 0.28.172.in-addr.arpa /etc/bind/zones/db.172.28.0 2>&1 | grep -q "OK"; then
    ok "zone 0.28.172.in-addr.arpa"
else
    fail "zone 0.28.172.in-addr.arpa"
fi

# -- 3. DNS queries (UDP) -----------------------------------------------------
hdr "DNS queries (UDP)"
A=$(docker exec client dig @"$NS" ns1.lab.internal A +short 2>/dev/null || true)
[[ "$A" == "172.28.0.2" ]] && ok "A ns1.lab.internal ? $A" || fail "A ns1.lab.internal (got: '$A')"

A=$(docker exec client dig @"$NS" client.lab.internal A +short 2>/dev/null || true)
[[ "$A" == "172.28.0.10" ]] && ok "A client.lab.internal ? $A" || fail "A client.lab.internal (got: '$A')"

PTR=$(docker exec client dig @"$NS" -x 172.28.0.2 +short 2>/dev/null || true)
[[ "$PTR" == "ns1.lab.internal." ]] && ok "PTR 172.28.0.2 ? $PTR" || fail "PTR 172.28.0.2 (got: '$PTR')"

NS_REC=$(docker exec client dig @"$NS" lab.internal NS +short 2>/dev/null || true)
[[ -n "$NS_REC" ]] && ok "NS lab.internal ? $NS_REC" || fail "NS lab.internal (empty)"

# -- 4. DNS queries (TCP) -----------------------------------------------------
hdr "DNS queries (TCP)"
A_TCP=$(docker exec client dig @"$NS" ns1.lab.internal A +short +tcp 2>/dev/null || true)
[[ "$A_TCP" == "172.28.0.2" ]] && ok "A ns1.lab.internal TCP ? $A_TCP" || fail "A ns1.lab.internal TCP (got: '$A_TCP')"

# -- 5. nsupdate (TSIG dynamic update) ----------------------------------------
hdr "nsupdate dynamic update"
docker exec client /scripts/nsupdate-add.sh verify-host 172.28.0.99 > /dev/null 2>&1 && ok "nsupdate add verify-host" || fail "nsupdate add verify-host"
VHOST=$(docker exec client dig @"$NS" verify-host.lab.internal A +short 2>/dev/null || true)
[[ "$VHOST" == "172.28.0.99" ]] && ok "A verify-host.lab.internal ? $VHOST" || fail "A verify-host.lab.internal (got: '$VHOST')"
docker exec client /scripts/nsupdate-del.sh verify-host 172.28.0.99 > /dev/null 2>&1 && ok "nsupdate del verify-host" || fail "nsupdate del verify-host"

# -- 6. rndc status -----------------------------------------------------------
hdr "rndc"
if docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf status 2>&1 | grep -q "server is up and running"; then
    ok "rndc status"
else
    fail "rndc status (unexpected output)"
fi

# -- Summary ------------------------------------------------------------------
echo
echo "??????????????????????????????????"
echo "  Results: ${PASS} passed, ${FAIL} failed"
echo "??????????????????????????????????"
[[ $FAIL -eq 0 ]]
