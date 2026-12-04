#!/bin/sh
# Build step: copy each profile's TLS options and router out of the Traefik dynamic configuration
# that is actually loaded, so the config pages always show exactly what is running.
#   $1 = directory with abc/ and d/ (Traefik dynamic config) and traefik-version.txt
#   $2 = output directory (served as /config/)
set -eu
SRC=$1
OUT=$2
mkdir -p "$OUT"

esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

for p in A B C D; do
    lower=$(echo "$p" | tr A-Z a-z)
    dir=abc; [ "$p" = D ] && dir=d
    file="$SRC/$dir/profile-$lower.yml"
    [ -s "$file" ] || { echo "extract-config: missing $file" >&2; exit 1; }

    # Shown on the config page: the whole file except the lab's status-page header middleware
    grep -v '^ *middlewares: \[lab-profile-' "$file" | esc > "$OUT/profile-$lower.inc"

    # Settings as "key<TAB>value" lines for the compare page (same keys as the other labs)
    {
        awk '
            $1 == "minVersion:" { v = $2; sub(/^VersionTLS1/, "TLSv1.", v); print "protocol\t" v }
            $1 == "curvePreferences:" { $1 = ""; v = $0; gsub(/[][ ]/, "", v); gsub(/,/, ":", v); print "groups\t" v }
            $1 == "disableSessionTickets:" && $2 == "true" { print "tickets\toff" }
            $1 == "cipherSuites:" { $1 = ""; v = $0; gsub(/[][ ]/, "", v); gsub(/,/, ":", v); print "tls12\t" v }
        ' "$file"
        awk '$1 == "-" && $2 == "certFile:" { print "cert\t" $3 }' "$SRC/$dir/lab.yml"
    } > "$OUT/profile-$lower.tsv"

    # Certificates of this profile for the status page
    awk -F'\t' '$1 == "cert" { print $2 }' "$OUT/profile-$lower.tsv" | sed \
        -e 's|.*/server-p384\.crt|<code>ECDSA P-384</code>|' \
        -e 's|.*/server-rsa3072\.crt|<code>RSA 3072</code>|' \
        -e 's|.*/server-mldsa87\.crt|<code>ML-DSA-87</code>|' | paste -sd' ' - | sed 's|</code> <code>|</code>, <code>|g' > "$OUT/certs-$p.html"

    # Key exchange for the status page: Traefik passes no TLS details to the backend, but if every
    # allowed group is ML-KEM based, any successful handshake was post-quantum.
    groups=$(awk -F'\t' '$1 == "groups" { print $2 }' "$OUT/profile-$lower.tsv")
    list=$(echo "$groups" | tr ':' '\n' | sed 's|.*|<code>&</code>|' | paste -sd' ' - | sed 's|</code> <code>|</code>, <code>|g')
    echo "$list" > "$OUT/groups-$p.html"
    if [ -n "$groups" ] && ! echo "$groups" | tr ':' '\n' | grep -qv 'MLKEM'; then
        printf '<span class="kx-pq"><b>PQ</b>Post-quantum</span><span class="kx-why">This port accepts only ML-KEM groups (%s), so this connection used one of them.</span>\n' "$list" > "$OUT/kx-$p.html"
    else
        printf '<span class="kx-mixed">Not guaranteed</span><span class="kx-why">Allowed groups: %s. Classical groups are allowed: post-quantum only if your client offered ML-KEM.</span>\n' "$list" > "$OUT/kx-$p.html"
    fi
done

# Lab-wide TLS settings (certificate, options for unknown names) of instance 1
awk '/^http:/ { exit } { print }' "$SRC/abc/lab.yml" | sed -e '/^$/d' | esc > "$OUT/global.inc"

# Traefik and Go version for the status page
sed -n 's/^Version: *//p' "$SRC/traefik-version.txt" | esc > "$OUT/traefik-version.html"
sed -n 's/^Go version: *//p' "$SRC/traefik-version.txt" | esc > "$OUT/go-version.html"

echo "extract-config: wrote $(ls "$OUT" | tr '\n' ' ')"
