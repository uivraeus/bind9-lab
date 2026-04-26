# BIND9 DNS Lab

A reproducible local DNS lab using Docker Compose with:

- Deterministic container IPs on a dedicated `172.28.0.0/24` bridge network
- One authoritative BIND 9.20 server (`ns1` at `172.28.0.2`)
- One client container (`client` at `172.28.0.10`)
- TSIG-secured dynamic updates via `nsupdate`
- `rndc` management channel
- No host port publishing (fully internal)

## Addressing

| Container | IP           | FQDN               |
|-----------|--------------|---------------------|
| ns1       | 172.28.0.2   | ns1.lab.internal    |
| client    | 172.28.0.10  | client.lab.internal |

## Prerequisites

**Host machine:**
- Docker and Docker Compose plugin
- `openssl` — used by `scripts/gen-keys.sh` to generate the TSIG key secret (available on virtually every Linux/macOS host; no additional install needed)

No `bind9` or `bind9utils` packages are required on the host — `rndc-confgen` runs inside a
disposable container using the same image as `ns1`.

**Client container** — DNS tools are installed automatically on startup by a small
entrypoint wrapper in `compose.yaml`.

## Quick Start

```bash
# 1. Bring the lab up (also generates TSIG/rndc keys idempotently)
./lab-up.sh

# 2. Verify
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf status
docker exec ns1 named-checkconf /etc/bind/named.conf
./scripts/verify.sh
```

`scripts/verify.sh` now waits (bounded timeout) for DNS tools in `client` before running checks,
so immediate post-start runs are deterministic.

## Dynamic Updates (from client)

```bash
# Shell into client first
docker exec -it client bash

# Add a record
/scripts/nsupdate-add.sh web 172.28.0.20

# Remove a record
/scripts/nsupdate-del.sh web 172.28.0.20
```

**Zone file lifecycle** — `./zones/` contains the authoritative zone source and is tracked
in git. At startup, `init-perms` copies these files into the `bind_zones` Docker volume
that `ns1` mounts read-write. All runtime state (journals, `rndc sync` results) stays
inside the volume and never touches the working tree.

To reset to the committed baseline:
```bash
./lab-down.sh          # removes containers and volumes
./lab-up.sh            # re-seeds bind_zones from ./zones/
```

To inspect the live zone state (including dynamic updates flushed back by sync):
```bash
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf sync
docker exec ns1 pebble pull /etc/bind/zones/db.lab.internal /proc/self/fd/1
```

## DNS Queries

```bash
# Forward lookup
docker exec client dig @172.28.0.2 ns1.lab.internal A +short

# Reverse lookup
docker exec client dig @172.28.0.2 -x 172.28.0.2 +short

# TCP query
docker exec client dig @172.28.0.2 lab.internal NS +tcp
```

## rndc Management (from ns1)

```bash
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf status
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf reload
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf flush
docker exec ns1 rndc -c /etc/bind/conf.d/rndc.conf zonestatus lab.internal
```

## Logs

```bash
# Pebble daemon/startup events (what Docker captures by default)
docker compose logs -f ns1

# BIND service logs collected by Pebble for dns-server
docker exec ns1 pebble logs -f
```

On this rock image, `pebble logs` shows detailed `named` output (dns-server service stream)
while `docker compose logs` shows only Pebble daemon events.
`named` runs with `-g` (the rock default), which suppresses any `logging {}` config;
no `named.conf.logging` file is needed.

## Tear Down

```bash
./lab-down.sh           # stop and delete containers + volumes
```

## Key Files

```
compose.yaml                   # service definitions and network
config/
  named.conf                   # include chain (top-level)
  named.conf.options           # ACL, listen-on, recursion=no
  named.conf.controls          # rndc channel
  named.conf.local             # zone declarations + update-policy
  tsig.key                     # TSIG key  [NOT committed]
  rndc.key                     # rndc key  [NOT committed]
  rndc.conf                    # rndc client config [NOT committed]
zones/
  db.lab.internal              # forward zone (seed — never written at runtime)
  db.172.28.0                  # reverse zone (seed — never written at runtime)
scripts/
  gen-keys.sh                  # key generation (run on host)
  nsupdate-add.sh              # add A+PTR (run in client)
  nsupdate-del.sh              # remove A+PTR (run in client)
lab-up.sh                      # start helper
lab-down.sh                    # stop helper
```

## Expanding the Lab

- Add more hosts by appending A/PTR records to zone files and updating the serial.
- Add a secondary (`ns2`) by defining a `slaves` zone and mirroring the compose service pattern.
- Extend the `update-policy` to grant additional record types as needed.

---

## Appendix: Dynamic Update Authentication — Session Key vs Explicit TSIG

BIND supports two mechanisms for authenticating dynamic DNS updates. This lab uses
explicit TSIG; the session key mechanism is explicitly suppressed in
`named.conf.options`. This appendix explains why.

### Session key (`nsupdate -l`) — suppressed here

When a zone has an `update-policy` statement, BIND auto-generates a random HMAC key
at startup and writes it to `session.key` (default: `/run/named/session.key`).
Any process that can read that file can call `nsupdate -l` without presenting a key
explicitly — BIND trusts it because filesystem access implies co-location.

Typical `named.conf.local` for this pattern:
```
zone "example.internal" {
    type master;
    update-policy { grant local-ddns zonesub ANY; };
};
```

Typical update call:
```bash
nsupdate -l <<EOF
update add web.example.internal 60 A 192.168.1.20
send
EOF
```

This only works when the update client and named **share a filesystem** — e.g. an ISC
DHCP server running on the same host as named. The moment the client is in a separate
container or on a separate host, it cannot read `session.key` and this mechanism fails.

In this lab `session-keyfile none` suppresses session key generation entirely, which
also eliminates the `couldn't mkdir //run/named` permission warnings that would
otherwise appear because the rock image runs named without write access to `/run`.

### Explicit TSIG key (`nsupdate -k`) — used here

A pre-shared HMAC key is generated once with `tsig-keygen`, distributed to both named
and the update client as a file, and referenced by name in `update-policy`:

```
update-policy {
  grant tsig-update-key subdomain lab.internal. A TXT;
};
```

The client signs each update request with the key:
```bash
nsupdate -k /etc/bind/conf.d/tsig.key <<EOF
update add web.lab.internal 60 A 172.28.0.20
send
EOF
```

Because authentication is cryptographic rather than filesystem-based, this works
across **any network boundary** — separate containers, separate hosts, or remote
clients. It is the correct mechanism for any containerised or distributed deployment.
