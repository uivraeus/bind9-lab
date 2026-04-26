terraform {
  required_providers {
    dns = {
      source  = "hashicorp/dns"
      version = ">= 3.5, < 4.0"
    }
  }
}

# Source /scripts/tf-env.sh before running terraform — it exports
# TF_VAR_dns_key_secret from the mounted tsig.key file.
# Using ephemeral = true keeps the secret out of the terraform.tfstate file.
variable "dns_key_secret" {
  description = "Base64-encoded TSIG shared secret (set via TF_VAR_dns_key_secret)"
  sensitive   = true
  ephemeral   = true
}

provider "dns" {
  update {
    server        = "172.28.0.2"
    key_name      = "tsig-update-key."
    key_algorithm = "hmac-sha256"
    key_secret    = var.dns_key_secret
  }
}

# ---------- zone records ----------
# Edit `hosts` to manage records. Each entry is a map with:
#   addresses  — list of IPv4 addresses (creates one A record set + one PTR per IP)
#
# Future keys (not yet active): txt, cname, mx, ...

locals {
  hosts = {
    "ulf" = {
      addresses = ["172.28.0.100"]
    }
  }

  # Flatten to one PTR entry per (hostname, IP) pair so each gets its own resource.
  ptr_records = {
    for pair in flatten([
      for name, attrs in local.hosts : [
        for ip in attrs.addresses : {
          key  = "${name}__${replace(ip, ".", "_")}"
          name = name
          ip   = ip
        }
      ]
    ]) : pair.key => pair
  }
}

resource "dns_a_record_set" "hosts" {
  for_each  = local.hosts
  zone      = "lab.internal."
  name      = each.key
  addresses = each.value.addresses
  ttl       = 300
}

resource "dns_ptr_record" "hosts" {
  for_each = local.ptr_records
  zone     = "0.28.172.in-addr.arpa."
  name     = split(".", each.value.ip)[3]
  ptr      = "${each.value.name}.lab.internal."
  ttl      = 300
}
