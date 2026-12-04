# NGINX with the PQC profiles from recommendations/nginx.md.
# nginx:1-alpine is built with and runs on OpenSSL 3.5 (ML-KEM / ML-DSA support).
# Build context is ./docker: pages, scripts and icons shared by all products come from docker/common.
FROM nginx:1-alpine

COPY nginx/pqc-profiles.conf /etc/nginx/conf.d/default.conf
COPY nginx/pqc-lab-pages.conf /etc/nginx/pqc-lab-pages.conf
COPY common/htdocs/ /usr/share/nginx/pqc/
COPY nginx/htdocs/ /usr/share/nginx/pqc/
COPY nginx/extract-config.sh /usr/local/bin/extract-config

RUN sh /usr/local/bin/extract-config /etc/nginx/conf.d/default.conf /usr/share/nginx/pqc/config

EXPOSE 9453 9454 9455 9456

# Healthy once profile A completes a TLS handshake (curl here is linked against OpenSSL 3.5).
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD curl -fso /dev/null --cacert /pki/ca-p384.crt --resolve pqc.test:9453:127.0.0.1 https://pqc.test:9453/ || exit 1
