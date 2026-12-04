#!/bin/sh
# Build step: copy each profile's server {} block out of the NGINX config that is actually
# loaded, so the config pages always show exactly what is running.
#   $1 = NGINX config file, $2 = output directory (served as /config/)
# Lab-only lines (the status page include and its "set $pqc_..." variables) are left out.
set -eu
CONF=$1
OUT=$2
mkdir -p "$OUT"

esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

for p in A B C D; do
    lower=$(echo "$p" | tr A-Z a-z)
    awk -v p="$p" '
        $0 ~ "^# Profile " p " " { on = 1 }
        on && /^# -+$/            { next }
        on                        { print }
        on && /^}/                { exit }
    ' "$CONF" | grep -vE '^\s*(include /etc/nginx/pqc-lab-pages\.conf|set \$pqc_)' > "$OUT/profile-$lower.raw"
    [ -s "$OUT/profile-$lower.raw" ] || { echo "extract-config: no block for profile $p" >&2; exit 1; }
    esc < "$OUT/profile-$lower.raw" > "$OUT/profile-$lower.inc"

    # Settings as "key<TAB>value" lines for the compare page (same keys as the Apache lab)
    sed 's/;[[:space:]]*$//' "$OUT/profile-$lower.raw" | awk '
        $1 == "ssl_protocols"                                   { $1 = ""; print "protocol\t" substr($0, 2) }
        $1 == "ssl_ecdh_curve"                                  { print "groups\t" $2 }
        $1 == "ssl_conf_command" && $2 == "Ciphersuites"        { print "tls13\t" $3 }
        $1 == "ssl_conf_command" && $2 == "SignatureAlgorithms" { print "sigalgs\t" $3 }
        $1 == "ssl_ciphers"                                     { print "tls12\t" $2 }
        $1 == "ssl_certificate"                                 { print "cert\t" $2 }
        $1 == "ssl_prefer_server_ciphers"                       { print "order\t" $2 }
        $1 == "ssl_session_tickets"                             { print "tickets\t" $2 }
    ' > "$OUT/profile-$lower.tsv"
    rm "$OUT/profile-$lower.raw"

    # Certificates of this profile for the status page (/config/certs-A.html etc.): NGINX has no
    # variable for the certificate it served, so the page lists what the profile can serve.
    awk -F'\t' '$1 == "cert" { print $2 }' "$OUT/profile-$lower.tsv" | sed \
        -e 's|.*/server-p384\.crt|<code>ECDSA P-384</code>|' \
        -e 's|.*/server-rsa3072\.crt|<code>RSA 3072</code>|' \
        -e 's|.*/server-mldsa87\.crt|<code>ML-DSA-87</code>|' | paste -sd' ' - | sed 's|</code> <code>|</code>, <code>|g' > "$OUT/certs-$p.html"
done

# http {} context directives that every profile depends on (everything before the first profile)
awk '/^# -+$/ { exit } /^[a-z]/ { print }' "$CONF" | esc > "$OUT/global.inc"

# TLS library NGINX was built with, for the status page
nginx -V 2>&1 | sed -n 's/^built with //p' | esc > "$OUT/openssl.html"

echo "extract-config: wrote $(ls "$OUT" | tr '\n' ' ')"
