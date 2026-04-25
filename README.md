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
- `bind9` and `bind9utils` — needed by `scripts/gen-keys.sh` to generate key material
  ```bash
  sudo apt-get install -y bind9 bind9utils   # Debian/Ubuntu
  ```

**Client container** — the `ubuntu:22.04` image does not include DNS tools; install them after first start:
  ```bash
  docker exec client apt-get update -qq && docker exec client apt-get install -y dnsutils
  ```
  Or add an `entrypoint` wrapper in `compose.yaml` to install on startup.

## Quick Start

```bash
# 1. Bring the lab up (also generates TSIG/rndc keys idempotently)
./lab-up.sh

# 2. Verify
docker exec ns1 rndc status
docker exec ns1 named-checkconf /etc/bind/named.conf
```

## Dynamic Updates (from client)

```bash
# Shell into client first
docker exec -it client bash

# Add a record
/scripts/nsupdate-add.sh web 172.28.0.20

# Remove a record
/scripts/nsupdate-del.sh web 172.28.0.20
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
docker exec ns1 rndc status
docker exec ns1 rndc reload
docker exec ns1 rndc flush
docker exec ns1 rndc zonestatus lab.internal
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
./lab-down.sh           # stop; keep named volumes
./lab-down.sh --wipe    # stop and delete volumes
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
  db.lab.internal              # forward zone
  db.172.28.0                  # reverse zone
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
