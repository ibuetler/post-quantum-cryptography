# Apache httpd with the PQC profiles from recommendations/apache.md.
# httpd:2.4 is Debian 13 based and links mod_ssl against OpenSSL 3.5 (ML-KEM / ML-DSA support).
# Build context is ./docker: pages, scripts and icons shared by all products come from docker/common.
FROM httpd:2.4

COPY apache/pqc-profiles.conf /usr/local/apache2/conf/extra/pqc-profiles.conf
COPY common/htdocs/ /usr/local/apache2/htdocs/pqc/
COPY apache/htdocs/ /usr/local/apache2/htdocs/pqc/
COPY apache/extract-config.sh /usr/local/bin/extract-config

RUN echo "Include conf/extra/pqc-profiles.conf" >> /usr/local/apache2/conf/httpd.conf \
 && sh /usr/local/bin/extract-config /usr/local/apache2/conf/extra/pqc-profiles.conf /usr/local/apache2/htdocs/pqc/config

EXPOSE 9443 9444 9445 9446

# Healthy once profile A completes a TLS handshake.
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD echo | openssl s_client -connect 127.0.0.1:9443 -brief >/dev/null 2>&1 || exit 1
