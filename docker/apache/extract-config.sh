#!/bin/sh
# Build step: copy each profile's <VirtualHost> block out of the Apache config that is actually
# loaded, so the config pages always show exactly what is running.
#   $1 = Apache config file, $2 = output directory (served as /config/)
# Lab-only lines (DocumentRoot, SetEnv for the status page) are left out; everything else is verbatim.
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
        on && /^<\/VirtualHost>/  { exit }
    ' "$CONF" | grep -vE '^\s*(DocumentRoot|SetEnv)\b' > "$OUT/profile-$lower.raw"
    [ -s "$OUT/profile-$lower.raw" ] || { echo "extract-config: no block for profile $p" >&2; exit 1; }
    esc < "$OUT/profile-$lower.raw" > "$OUT/profile-$lower.inc"

    # Settings as "key<TAB>value" lines for the compare page
    awk '
        $1 == "SSLProtocol"                                   { $1 = ""; print "protocol\t" substr($0, 2) }
        $1 == "SSLOpenSSLConfCmd" && $2 == "Groups"            { print "groups\t" $3 }
        $1 == "SSLOpenSSLConfCmd" && $2 == "SignatureAlgorithms" { print "sigalgs\t" $3 }
        $1 == "SSLCipherSuite" && $2 == "TLSv1.3"             { print "tls13\t" $3 }
        $1 == "SSLCipherSuite" && $2 != "TLSv1.3"             { print "tls12\t" $2 }
        $1 == "SSLCertificateFile"                            { print "cert\t" $2 }
        $1 == "SSLHonorCipherOrder"                           { print "order\t" $2 }
        $1 == "SSLSessionTickets"                             { print "tickets\t" $2 }
    ' "$OUT/profile-$lower.raw" > "$OUT/profile-$lower.tsv"
    rm "$OUT/profile-$lower.raw"

    # Key exchange snippet for the status page (/config/kx-A.html etc.). mod_ssl cannot report the
    # negotiated group, but if every allowed group is ML-KEM based, any successful handshake was post-quantum.
    groups=$(awk -F'\t' '$1 == "groups" { print $2 }' "$OUT/profile-$lower.tsv")
    list=$(echo "$groups" | tr ':' '\n' | sed 's|.*|<code>&</code>|' | paste -sd' ' - | sed 's|</code> <code>|</code>, <code>|g')
    if [ -n "$groups" ] && ! echo "$groups" | tr ':' '\n' | grep -qv 'MLKEM'; then
        printf '<span class="kx-pq"><b>PQ</b>Post-quantum</span><span class="kx-why">This profile allows only ML-KEM groups (%s), so this connection used one of them.</span>\n' "$list" > "$OUT/kx-$p.html"
    else
        printf '<span class="kx-mixed">Not guaranteed</span><span class="kx-why">Allowed groups: %s. Classical groups are allowed, check the client side.</span>\n' "${list:-OpenSSL default}" > "$OUT/kx-$p.html"
    fi
done

# Global directives that every profile depends on
grep -E '^(LoadModule (ssl|socache_shmcb)_module|SSLSessionCache)' "$CONF" | esc > "$OUT/global.inc"

echo "extract-config: wrote $(ls "$OUT" | tr '\n' ' ')"
