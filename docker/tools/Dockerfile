# PQC lab tools: OpenSSL >= 3.5 for creating the lab PKI and running handshake tests.
FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssl ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY generate-pki.sh /usr/local/bin/generate-pki
COPY test-profiles.sh /usr/local/bin/test-profiles
RUN chmod 755 /usr/local/bin/generate-pki /usr/local/bin/test-profiles

CMD ["generate-pki"]
