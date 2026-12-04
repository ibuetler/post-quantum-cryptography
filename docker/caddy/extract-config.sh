#!/bin/sh
# Build step: copy each profile's site block out of the Caddyfile that is actually loaded,
# so the config pages always show exactly what is running.
#   $1 = Caddyfile, $2 = output directory (served as /config/)
# Lab-only lines (the status page import and its "vars") are left out.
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
    ' "$CONF" | grep -vE '^\s*(import lab-pages|vars profile)' > "$OUT/profile-$lower.raw"
    [ -s "$OUT/profile-$lower.raw" ] || { echo "extract-config: no block for profile $p" >&2; exit 1; }
    esc < "$OUT/profile-$lower.raw" > "$OUT/profile-$lower.inc"

    # Settings as "key<TAB>value" lines for the compare page (same keys as the other labs)
    awk '
        $1 == "protocols" { v = $2; sub(/^tls/, "TLSv", v); print "protocol\t" v }
        $1 == "curves"    { $1 = ""; v = substr($0, 2); gsub(/ /, ":", v); print "groups\t" v }
        $1 == "ciphers"   { $1 = ""; v = substr($0, 2); gsub(/ /, ":", v); print "tls12\t" v }
        $1 == "tls"       { print "cert\t" $2 }
    ' "$OUT/profile-$lower.raw" > "$OUT/profile-$lower.tsv"
    # Added to the JSON config by the lab entrypoint (not possible in the Caddyfile)
    printf 'tickets\toff (JSON)\n' >> "$OUT/profile-$lower.tsv"
    rm "$OUT/profile-$lower.raw"

    awk -F'\t' '$1 == "cert" { print $2 }' "$OUT/profile-$lower.tsv" | sed \
        -e 's|.*/server-p384\.crt|<code>ECDSA P-384</code>|' \
        -e 's|.*/server-rsa3072\.crt|<code>RSA 3072</code>|' \
        -e 's|.*/server-mldsa87\.crt|<code>ML-DSA-87</code>|' | paste -sd' ' - | sed 's|</code> <code>|</code>, <code>|g' > "$OUT/certs-$p.html"
done

# Global part: the header comment and the global options block (everything before the snippet)
awk '/^# Lab status/ { exit } { print }' "$CONF" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' | esc > "$OUT/global.inc"

echo "extract-config: wrote $(ls "$OUT" | tr '\n' ' ')"
