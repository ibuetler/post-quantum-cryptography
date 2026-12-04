# Apache httpd with the PQC profiles from recommendations/apache.md.
# httpd:2.4 is Debian 13 based and links mod_ssl against OpenSSL 3.5 (ML-KEM / ML-DSA support).
FROM httpd:2.4

COPY pqc-profiles.conf /usr/local/apache2/conf/extra/pqc-profiles.conf

RUN echo "Include conf/extra/pqc-profiles.conf" >> /usr/local/apache2/conf/httpd.conf \
 && for p in a b c; do \
      mkdir -p /usr/local/apache2/htdocs/profile-$p; \
      printf '<!doctype html><title>PQC lab: Apache profile %s</title><h1>Apache PQC lab: profile %s</h1>\n' \
        "$(echo $p | tr a-z A-Z)" "$(echo $p | tr a-z A-Z)" > /usr/local/apache2/htdocs/profile-$p/index.html; \
    done

EXPOSE 8443 8444 8445

# Healthy once profile A completes a TLS handshake.
HEALTHCHECK --interval=5s --timeout=5s --start-period=5s --retries=10 \
  CMD echo | openssl s_client -connect 127.0.0.1:8443 -brief >/dev/null 2>&1 || exit 1
