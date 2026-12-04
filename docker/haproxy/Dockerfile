# HAProxy with the PQC profiles from recommendations/haproxy.md.
# haproxy:3.2 (LTS) is Debian 13 based and runs on OpenSSL 3.5 (ML-KEM / ML-DSA support).
# Build context is ./docker: scripts and icons shared by all products come from docker/common.
FROM haproxy:3.2

# Start as root so HAProxy can read the lab keys; "user haproxy" in haproxy.cfg drops privileges.
USER root

COPY haproxy/haproxy.cfg haproxy/lab-pages.cfg /usr/local/etc/haproxy/
COPY common/htdocs/ /tmp/pages-src/
COPY haproxy/htdocs/ /tmp/pages-src/
COPY haproxy/build-pages.sh /usr/local/bin/build-pages

RUN sh /usr/local/bin/build-pages /usr/local/etc/haproxy/haproxy.cfg /tmp/pages-src /usr/local/etc/haproxy/pages \
 && rm -rf /tmp/pages-src

EXPOSE 9463 9464 9465 9466

CMD ["haproxy", "-f", "/usr/local/etc/haproxy/haproxy.cfg", "-f", "/usr/local/etc/haproxy/lab-pages.cfg"]

# Healthy once profile A completes a TLS handshake.
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD echo | openssl s_client -connect 127.0.0.1:9463 -brief >/dev/null 2>&1 || exit 1
