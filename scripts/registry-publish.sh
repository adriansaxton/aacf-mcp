#!/usr/bin/env bash
# Maintainer script: publish this server to the official MCP Registry as com.adriansaxton/aacf (DNS authentication).
#
#   bash scripts/registry-publish.sh keys      # once: make a signing key, print the DNS TXT record and the private key
#   (add the TXT record at the DNS host, save the private key in a password manager)
#   bash scripts/registry-publish.sh publish   # each AACF release: log in with the key, publish server.json, show the entry
#
# Bump "version" in server.json to the AACF release served before publishing.
# The private key is never written to disk: step 2 reads it from a hidden prompt and step 1 deletes its copy.
set -euo pipefail
DOMAIN="adriansaxton.com"
NAME="com.adriansaxton/aacf"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d /tmp/mcp-registry.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

case "${1:-}" in
keys)
  cd "$WORK"
  umask 077
  openssl genpkey -algorithm Ed25519 -out key.pem
  PUBLIC_KEY="$(openssl pkey -in key.pem -pubout -outform DER | tail -c 32 | base64)"
  PRIVATE_KEY="$(openssl pkey -in key.pem -noout -text | grep -A3 "priv:" | tail -n +2 | tr -d ' :\n')"
  rm -f key.pem
  echo
  echo "1) In Cloudflare > adriansaxton.com > DNS > Records, add a TXT record:"
  echo "     Name:    @   (the apex, ${DOMAIN})"
  echo "     Content: v=MCPv1; k=ed25519; p=${PUBLIC_KEY}"
  echo "   If an older v=MCPv1 record exists, replace it rather than adding a second one."
  echo
  echo "2) Save this PRIVATE KEY in your password manager as 'MCP Registry signing key (${DOMAIN})'."
  echo "   It is shown once and not stored anywhere:"
  echo
  echo "     ${PRIVATE_KEY}"
  echo
  echo "Then clear the terminal (Ctrl+L / 'clear') and run:  bash $0 publish"
  ;;

publish)
  [ -f "$REPO/server.json" ] || { echo "no server.json in $REPO"; exit 1; }
  echo "Downloading mcp-publisher (latest release) into a temporary folder..."
  OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
  ARCH="$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')"
  curl -fsSL "https://github.com/modelcontextprotocol/registry/releases/latest/download/mcp-publisher_${OS}_${ARCH}.tar.gz" \
    | tar xz -C "$WORK" mcp-publisher
  PUB="$WORK/mcp-publisher"
  "$PUB" --version 2>/dev/null || true
  read -rsp "Paste the private key (hex, input hidden), then Enter: " PRIVATE_KEY; echo
  [ -n "$PRIVATE_KEY" ] || { echo "no key given"; exit 1; }
  cd "$REPO"
  "$PUB" login dns --domain "$DOMAIN" --private-key "$PRIVATE_KEY"
  unset PRIVATE_KEY
  "$PUB" publish
  "$PUB" logout || true
  echo
  echo "Registry entry:"
  curl -fsS "https://registry.modelcontextprotocol.io/v0.1/servers?search=${NAME}" | python3 -m json.tool | head -40
  ;;

*)
  echo "usage: bash $0 keys | publish"; exit 2 ;;
esac
