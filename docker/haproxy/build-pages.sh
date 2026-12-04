#!/bin/sh
# Build step: assemble the lab pages for HAProxy, which cannot include files at request time.
#   $1 = haproxy.cfg, $2 = source directory (htdocs + common files), $3 = output directory
# - copies static assets
# - extracts each profile's frontend for the config and compare pages (like the Apache/NGINX labs)
# - inlines <!--@include file --> markers
set -eu
CONF=$1
SRC=$2
OUT=$3
mkdir -p "$OUT/assets" "$OUT/config"

esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

# Inline <!--@include path --> (paths relative to $SRC, or config/... from $OUT), recursively one level
inline() {
    awk -v src="$SRC" -v out="$OUT" '
        # Print a line, replacing any <!--@include path --> marker (whole line or inline) with the file
        function expand(line,   pre, rest, path, n) {
            while ((n = index(line, "<!--@include ")) > 0) {
                pre = substr(line, 1, n - 1); rest = substr(line, n + 13)
                path = substr(rest, 1, index(rest, " -->") - 1)
                line = substr(rest, index(rest, " -->") + 4)
                if (pre ~ /^[ \t]*$/ && line ~ /^[ \t]*$/) { emit(path, 0); return }
                printf "%s", pre; emit(path, 1)
            }
            print line
        }
        # inline=1: drop the final newline of the file so it fits inside <pre>...</pre>
        function emit(path, inl,   f, l, prev, have) {
            f = (path ~ /^config\//) ? out "/" path : src "/" path
            have = 0
            while ((getline l < f) > 0) { if (have) { if (inl) print prev; else expand(prev) } prev = l; have = 1 }
            close(f)
            if (have) { if (inl) printf "%s", prev; else expand(prev) }
        }
        { expand($0) }
    '
}

# Static files
cp "$SRC"/assets/*.css "$SRC"/assets/*.js "$OUT/assets/"
cp "$SRC"/favicon.ico "$SRC"/favicon.svg "$SRC"/apple-touch-icon.png "$OUT/"

# Profile frontends -> profile-x.inc (shown) and profile-x.tsv (compare page)
for p in A B C D; do
    lower=$(echo "$p" | tr A-Z a-z)
    awk -v p="$p" '
        $0 ~ "^# Profile " p " " { on = 1 }
        on && /^# -+$/            { next }
        on && /^$/ && seen        { exit }
        on && /^frontend /        { seen = 1 }
        on                        { print }
    ' "$CONF" | grep -vE '^\s*(http-request set-var(-fmt)?\(txn\.pqc_|default_backend lab_pages)' > "$OUT/config/profile-$lower.raw"
    [ -s "$OUT/config/profile-$lower.raw" ] || { echo "build-pages: no block for profile $p" >&2; exit 1; }
    esc < "$OUT/config/profile-$lower.raw" > "$OUT/config/profile-$lower.inc"

    # Bind options as "key<TAB>value" (same keys as the other labs)
    awk '$1 == "bind" {
        for (i = 2; i <= NF; i++) {
            if ($i == "crt")                   print "cert\t" $(++i)
            else if ($i == "ssl-min-ver")      print "protocol\t" $(++i)
            else if ($i == "curves")           print "groups\t" $(++i)
            else if ($i == "ciphersuites")     print "tls13\t" $(++i)
            else if ($i == "ciphers")          print "tls12\t" $(++i)
            else if ($i == "sigalgs")          print "sigalgs\t" $(++i)
            else if ($i == "prefer-client-ciphers") print "order\tclient"
            else if ($i == "no-tls-tickets")   print "tickets\toff"
        }
    }' "$OUT/config/profile-$lower.raw" > "$OUT/config/profile-$lower.tsv"
    rm "$OUT/config/profile-$lower.raw"
done

# global section, without the lab's logging line
awk '/^global/ { on = 1 } on && /^$/ { exit } on { print }' "$CONF" | grep -v "^\s*log " | esc > "$OUT/config/global.inc"

# Versions for the status page
HAPROXY=$(haproxy -v | sed -n 's/^HAProxy version \([^ ]*\).*/\1/p')
OPENSSL=$(haproxy -vv 2>&1 | sed -n 's/^Running on SSL library version : //p')

# Pages
inline < "$SRC/index.html" | sed -e "s|@HAPROXY@|$HAPROXY|g" -e "s|@OPENSSL@|$OPENSSL|g" > "$OUT/index.html"
inline < "$SRC/compare.html" > "$OUT/compare.html"
for p in a b c d; do
    sed "s/@P@/$p/g" "$SRC/config-template.html" | inline | sed "s/<title>\(.*\)profile $p</<title>\1profile $(echo $p | tr a-z A-Z)</" > "$OUT/config-$p.html"
done

# log-format templates must not contain a bare "%"
if grep -n '%[^[%]' "$OUT/index.html"; then echo "build-pages: bare % in index.html" >&2; exit 1; fi

echo "build-pages: wrote $(cd "$OUT" && find . -type f | sort | tr '\n' ' ')"
