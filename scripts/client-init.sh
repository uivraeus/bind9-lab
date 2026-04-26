#!/bin/bash
# client-init.sh — initialize the client container with required tools.
set -e
export DEBIAN_FRONTEND=noninteractive

# Check what needs installing
needs_update=false
if ! command -v dig >/dev/null 2>&1 || ! command -v terraform >/dev/null 2>&1; then
  needs_update=true
fi

if $needs_update; then
  apt-get update -qq
fi

# Install dnsutils if missing
if ! command -v dig >/dev/null 2>&1; then
  apt-get install -y -qq dnsutils
fi

# Install terraform from HashiCorp releases API if missing
if ! command -v terraform >/dev/null 2>&1; then
  apt-get install -y -qq curl unzip
  ARCH=$(dpkg --print-architecture)
  TF_VERSION=$(curl -fsSL https://api.releases.hashicorp.com/v1/releases/terraform/latest \
    | grep -o '"version":"[^"]*"' | head -1 | cut -d'"' -f4)
  curl -fsSL "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_${ARCH}.zip" \
    -o /tmp/terraform.zip
  unzip -q /tmp/terraform.zip -d /usr/local/bin/
  rm /tmp/terraform.zip
fi

# Keep container running
exec sleep infinity
