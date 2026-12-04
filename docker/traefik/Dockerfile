# Traefik with the PQC profiles from recommendations/traefik.md.
# Traefik v3 is built with Go 1.27, whose crypto/tls has the hybrid ML-KEM groups and ML-DSA.
# One image, two instances (see docker-compose.yml): profiles A-C, and profile D.
# Build context is ./docker.
FROM traefik:v3

# openssl: convert the ML-DSA key to the seed-only form Go reads, and the health check
RUN apk add --no-cache openssl

COPY traefik/static-abc.yml traefik/static-d.yml /etc/traefik/
COPY traefik/dynamic-abc/ /etc/traefik/dynamic-abc/
COPY traefik/dynamic-d/ /etc/traefik/dynamic-d/
COPY traefik/pqc-entrypoint.sh /pqc-entrypoint.sh

ENTRYPOINT ["/bin/sh", "/pqc-entrypoint.sh"]
CMD ["traefik", "--configFile=/etc/traefik/static-abc.yml"]

EXPOSE 9473 9474 9475 9476

# Healthy once the instance completes a TLS handshake on its first port (all profiles accept SecP384r1MLKEM1024)
ENV PQC_HEALTH_PORT=9473
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD echo | openssl s_client -connect 127.0.0.1:${PQC_HEALTH_PORT} -servername pqc.test -groups SecP384r1MLKEM1024 -verify_return_error -CAfile /pki/ca-bundle.crt >/dev/null 2>&1 || exit 1
