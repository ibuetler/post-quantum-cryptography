# Landing page for the PQC lab: context and links to the test environments.
# Plain HTTP on port 80; TLS is terminated by the reverse proxy in front (Traefik).
# Build context is ./docker so the page reuses the stylesheet and icons from docker/common.
FROM nginx:1-alpine

COPY landing/nginx.conf /etc/nginx/conf.d/default.conf
COPY common/htdocs/ /usr/share/nginx/html/
COPY landing/htdocs/ /usr/share/nginx/html/

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=3s --retries=5 \
  CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1
