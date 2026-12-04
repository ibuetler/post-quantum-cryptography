# Caddy with the PQC profiles from recommendations/caddy.md (as far as Caddy allows them).
# caddy:2 is built with Go 1.27: hybrid X25519MLKEM768 and ML-DSA certificates.
# Build context is ./docker: scripts and icons shared by all products come from docker/common.
FROM caddy:2

# openssl: convert the ML-DSA key to the seed-only form Go reads, and the health check
RUN apk add --no-cache openssl

COPY caddy/Caddyfile /etc/caddy/Caddyfile
COPY common/htdocs/ /srv/pqc/
COPY caddy/htdocs/ /srv/pqc/
COPY caddy/extract-config.sh /usr/local/bin/extract-config
COPY caddy/pqc-entrypoint.sh /pqc-entrypoint.sh

RUN sh /usr/local/bin/extract-config /etc/caddy/Caddyfile /srv/pqc/config \
 && caddy version | cut -d' ' -f1 > /srv/pqc/config/caddy-version.html \
 && caddy build-info | sed -n 's/^go[[:space:]]*//p' > /srv/pqc/config/go-version.html

EXPOSE 9483 9484 9485 9486

ENTRYPOINT ["/bin/sh", "/pqc-entrypoint.sh"]

# Healthy once profile A completes a TLS handshake
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD echo | openssl s_client -connect 127.0.0.1:9483 -servername pqc.test -verify_return_error -CAfile /pki/ca-bundle.crt >/dev/null 2>&1 || exit 1
