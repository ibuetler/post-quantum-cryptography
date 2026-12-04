#!/bin/sh
# Lab entrypoint: Go's crypto/x509 only loads ML-DSA private keys in "seed-only" form, while the
# lab PKI (OpenSSL) writes seed and expanded key. Convert a copy, then start Traefik as usual.
set -e
if [ -f /pki/server-mldsa87.key ]; then
    mkdir -p /run/pqc
    openssl pkey -in /pki/server-mldsa87.key -provparam ml-dsa.output_formats=seed-only -out /run/pqc/server-mldsa87.key
    chmod 600 /run/pqc/server-mldsa87.key
fi
exec /entrypoint.sh "$@"
