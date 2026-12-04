#!/bin/sh
# Lab entrypoint for Caddy:
# 1. Go's crypto/x509 only loads ML-DSA private keys in "seed-only" form; the lab PKI (OpenSSL)
#    writes seed and expanded key. Convert a copy.
# 2. The Caddyfile cannot disable session tickets. Adapt it to JSON and add
#    "session_tickets": {"disabled": true} to the tls app, then run that JSON.
set -e
mkdir -p /run/pqc
if [ -f /pki/server-mldsa87.key ]; then
    openssl pkey -in /pki/server-mldsa87.key -provparam ml-dsa.output_formats=seed-only -out /run/pqc/server-mldsa87.key
    chmod 600 /run/pqc/server-mldsa87.key
fi
caddy adapt --config /etc/caddy/Caddyfile --adapter caddyfile > /run/pqc/caddy.json
sed -i 's/"tls":{"certificates":/"tls":{"session_tickets":{"disabled":true},"certificates":/' /run/pqc/caddy.json
grep -q '"session_tickets":{"disabled":true}' /run/pqc/caddy.json || { echo "pqc-entrypoint: could not disable session tickets" >&2; exit 1; }
exec caddy run --config /run/pqc/caddy.json
