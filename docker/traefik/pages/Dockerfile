# Lab pages for the Traefik environment: status, configuration and compare pages, served by NGINX
# behind both Traefik instances (Traefik itself cannot serve files). The configuration shown is
# extracted from Traefik's dynamic configuration at build time.
# Build context is ./docker.
FROM traefik:v3 AS traefik
RUN traefik version > /traefik-version.txt

FROM nginx:1-alpine
COPY traefik/pages/nginx.conf /etc/nginx/conf.d/default.conf
COPY common/htdocs/ /usr/share/nginx/pqc/
COPY traefik/pages/htdocs/ /usr/share/nginx/pqc/
COPY traefik/dynamic-abc/ /tmp/cfg/abc/
COPY traefik/dynamic-d/ /tmp/cfg/d/
COPY --from=traefik /traefik-version.txt /tmp/cfg/
COPY traefik/pages/extract-config.sh /usr/local/bin/extract-config

RUN sh /usr/local/bin/extract-config /tmp/cfg /usr/share/nginx/pqc/config && rm -rf /tmp/cfg

EXPOSE 8080
