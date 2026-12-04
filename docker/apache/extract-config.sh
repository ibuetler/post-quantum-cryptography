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

for p in A B C; do
    lower=$(echo "$p" | tr A-Z a-z)
    awk -v p="$p" '
        $0 ~ "^# Profile " p " " { on = 1 }
        on && /^# -+$/            { next }
        on                        { print }
        on && /^<\/VirtualHost>/  { exit }
    ' "$CONF" | grep -vE '^\s*(DocumentRoot|SetEnv)\b' | esc > "$OUT/profile-$lower.inc"
    [ -s "$OUT/profile-$lower.inc" ] || { echo "extract-config: no block for profile $p" >&2; exit 1; }
done

# Global directives that every profile depends on
grep -E '^(LoadModule (ssl|socache_shmcb)_module|SSLSessionCache)' "$CONF" | esc > "$OUT/global.inc"

echo "extract-config: wrote $(ls "$OUT" | tr '\n' ' ')"
