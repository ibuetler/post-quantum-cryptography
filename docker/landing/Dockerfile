# Landing page for the PQC lab: context and links to the test environments (Apache, later NGINX, ...).
# Plain HTTP on port 80; TLS is terminated by the reverse proxy in front (Traefik).
# Build context is ./docker so the page can reuse the lab stylesheet from docker/apache.
FROM nginx:1-alpine

COPY landing/nginx.conf /etc/nginx/conf.d/default.conf
COPY landing/htdocs/ /usr/share/nginx/html/
COPY apache/htdocs/assets/lab.css /usr/share/nginx/html/assets/lab.css
COPY apache/htdocs/favicon.ico apache/htdocs/favicon.svg apache/htdocs/apple-touch-icon.png /usr/share/nginx/html/

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=3s --retries=5 \
  CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1
