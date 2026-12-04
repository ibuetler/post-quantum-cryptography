#!/bin/sh
# Handshake test matrix for the PQC profiles A-D of every product in the lab
# (recommendations/<product>.md). Every case checks the expected outcome: the negotiated group
# (and signature algorithm where it matters), or a rejected handshake.
#
#   test-profiles                 # all products
#   test-profiles nginx           # one product
#
# Products are "name:host:port of profile A[:host of profile D]"; B, C and D use the next three ports.
# Exit code is the number of failed cases.
set -u

CAFILE=${CAFILE:-/pki/ca-bundle.crt}
PRODUCTS=${PRODUCTS:-"apache:apache:9443 nginx:nginx:9453 haproxy:haproxy:9463 traefik:traefik:9473:traefik-d caddy:caddy:9483"}

# Signature algorithms Chrome offers, in Chrome's order
BROWSER_SIGALGS=ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256:rsa_pkcs1_sha256:ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pkcs1_sha384:rsa_pss_rsae_sha512:rsa_pkcs1_sha512

pass=0; fail=0

# expect <label> <port> <expected group | REJECT | ANY> <expected signature type or ""> [s_client args]
expect() {
    label=$1; port=$2; want=$3; sig=$4; shift 4
    sni="-servername pqc.test"; case " $* " in *" -noservername "*) sni="" ;; esac
    out=$(echo | timeout 10 openssl s_client -connect "$HOST:$port" $sni \
          -CAfile "$CAFILE" -verify_return_error "$@" 2>&1)
    group=$(echo "$out" | sed -n 's/^Negotiated TLS1.3 group: //p' | head -1)
    # Classical groups are reported as "Peer Temp Key: X25519, 253 bits" instead
    # ("Server Temp Key" in OpenSSL < 3.5)
    if [ -z "$group" ] || [ "$group" = "<NULL>" ]; then
        group=$(echo "$out" | sed -n 's/^\(Peer\|Server\) Temp Key: \([^,]*\),.*/\2/p' | head -1)
    fi
    peer=$(echo "$out" | sed -n 's/^Peer signature type: //p' | head -1)
    proto=$(echo "$out" | sed -n 's/^New, \(TLSv[0-9.]*\), .*/\1/p' | head -1)
    ok=0
    if [ "$want" = "REJECT" ]; then
        echo "$out" | grep -q "^New, (NONE)\|alert\|:error:" && [ -z "$proto" ] && ok=1
        got="rejected"; [ -n "$proto" ] && got="$proto ${group:-}"
    else
        echo "$out" | grep -q "Verify return code: 0 (ok)" \
          && { [ "$want" = "ANY" ] || [ "$group" = "$want" ]; } \
          && { [ -z "$sig" ] || [ "$peer" = "$sig" ]; } && ok=1
        got="${proto:-failed} ${group:-} ${peer:-}"
    fi
    result "$ok" "$label" "$got"
}

# page_shows <label> <port> <text> [s_client args]: the status page contains <text>
page_shows() {
    label=$1; port=$2; text=$3; shift 3
    page=$(printf 'GET / HTTP/1.0\r\nHost: pqc.test\r\n\r\n' | timeout 10 openssl s_client -connect "$HOST:$port" \
           -servername pqc.test -CAfile "$CAFILE" -verify_return_error -quiet "$@" 2>/dev/null)
    ok=0; echo "$page" | grep -q "$text" && ok=1
    got="page has \"$text\""; [ $ok = 1 ] || got="not found"
    result "$ok" "$label" "$got"
}

result() {
    if [ "$1" = 1 ]; then pass=$((pass+1)); r="PASS"; else fail=$((fail+1)); r="FAIL"; fi
    printf '%-4s  %-58s  %s\n' "$r" "$2" "$3"
}

matrix() {
    name=$1; HOST=$2; A=$3; B=$(($3+1)); C=$(($3+2)); D=$(($3+3)); HOST_D=${4:-$2}; HOST_ABC=$2

    # Where products differ (see recommendations/<product>.md):
    # HAProxy prefers its ECDSA certificate over the client's signature order, and serves an ML-DSA
    # certificate next to an ECDSA one only without SNI, so Profile D is ML-DSA only there.
    a_browser_sig=rsa_pss_rsae_sha256; a_browser_label="browser signature list accepted (RSA-PSS SHA-256)"
    d_fallback=MLKEM1024; d_fallback_sig=ecdsa_secp384r1_sha384; d_fallback_label="MLKEM1024 + P-384 fallback certificate"
    # Traefik (Go crypto/tls) keeps one certificate per host name (no RSA fallback, D in its own
    # instance) and has no pure MLKEM1024, so C and D use the hybrid SecP384r1MLKEM1024 only.
    a_rsa=X25519MLKEM768; a_rsa_sig=rsa_pss_rsae_sha256; a_rsa_label="RSA-only client gets the RSA-3072 certificate"
    b_rsa=X25519MLKEM768; b_rsa_sig=rsa_pss_rsae_sha384; b_rsa_label="RSA-PSS SHA-384 client gets the RSA-3072 cert"
    c_pure=MLKEM1024; c_pure_sig=ecdsa_secp384r1_sha384; c_pure_label="MLKEM1024 client accepted"
    # Caddy (Go crypto/tls) accepts x25519mlkem768 as its only post-quantum group: no ML-KEM-1024
    # anywhere (C and D run the closest config), and signature algorithms cannot be restricted.
    cnsa=SecP384r1MLKEM1024; cnsa_label="CNSA hybrid client gets SecP384r1MLKEM1024"
    b_rsa256=REJECT; b_rsa256_sig=""; b_rsa256_label="RSA-PSS SHA-256-only client rejected"
    if [ "$name" = "caddy" ]; then
        cnsa=REJECT; cnsa_label="CNSA hybrid-only client rejected (not in Caddy)"
        b_rsa256=X25519MLKEM768; b_rsa256_sig=rsa_pss_rsae_sha256; b_rsa256_label="RSA-PSS SHA-256 accepted (sigalgs not settable)"
    fi
    if [ "$name" = "haproxy" ] || [ "$name" = "traefik" ] || [ "$name" = "caddy" ]; then
        a_browser_sig=ecdsa_secp384r1_sha384; a_browser_label="browser signature list gets ECDSA P-384/SHA-384"
        d_fallback=REJECT; d_fallback_sig=""; d_fallback_label="ECDSA-only client rejected (no fallback)"
    fi
    if [ "$name" = "traefik" ]; then
        a_rsa=REJECT; a_rsa_sig=""; a_rsa_label="RSA-only client rejected (one certificate per name)"
        b_rsa=REJECT; b_rsa_sig=""; b_rsa_label="RSA-PSS SHA-384 client rejected (no RSA certificate)"
        c_pure=REJECT; c_pure_sig=""; c_pure_label="pure MLKEM1024 client rejected (not in Go)"
    fi

    echo "== $name ($HOST, ports $A-$D)"
    echo
    echo "Profile A - compatible (port $A)"
    expect "browser-like client gets hybrid X25519MLKEM768"   "$A" X25519MLKEM768     "" -groups X25519MLKEM768:X25519
    expect "default client gets hybrid X25519MLKEM768"        "$A" X25519MLKEM768     ""
    expect "$cnsa_label"                                      "$A" "$cnsa"            "" -groups SecP384r1MLKEM1024
    expect "classical TLS 1.3 client falls back to X25519"    "$A" X25519             "" -groups X25519
    expect "$a_browser_label"                                 "$A" X25519MLKEM768     "$a_browser_sig" -groups X25519MLKEM768:X25519 -sigalgs "$BROWSER_SIGALGS"
    expect "$a_rsa_label"                                     "$A" "$a_rsa"           "$a_rsa_sig" -sigalgs rsa_pss_rsae_sha256
    expect "PKCS#1 v1.5-only client rejected"                 "$A" REJECT             "" -sigalgs rsa_pkcs1_sha256:rsa_pkcs1_sha384
    expect "ECDSA P-256-only client rejected"                 "$A" REJECT             "" -sigalgs ecdsa_secp256r1_sha256
    expect "TLS 1.2 client rejected"                          "$A" REJECT             "" -tls1_2
    echo

    echo "Profile B - post-quantum for browsers (port $B)"
    expect "browser-like client gets hybrid X25519MLKEM768"   "$B" X25519MLKEM768     "" -groups X25519MLKEM768:X25519
    expect "default client gets hybrid X25519MLKEM768"        "$B" X25519MLKEM768     ""
    expect "$cnsa_label"                                      "$B" "$cnsa"            "" -groups SecP384r1MLKEM1024
    expect "classical X25519 client rejected"                 "$B" REJECT             "" -groups X25519
    expect "classical P-256/P-384 client rejected"            "$B" REJECT             "" -groups secp256r1:secp384r1
    expect "browser signature list gets ECDSA P-384/SHA-384"  "$B" X25519MLKEM768     ecdsa_secp384r1_sha384 -groups X25519MLKEM768:X25519 -sigalgs "$BROWSER_SIGALGS"
    expect "$b_rsa_label"                                     "$B" "$b_rsa"           "$b_rsa_sig" -sigalgs rsa_pss_rsae_sha384
    expect "$b_rsa256_label"                                  "$B" "$b_rsa256"        "$b_rsa256_sig" -sigalgs rsa_pss_rsae_sha256
    expect "TLS 1.2 client rejected"                          "$B" REJECT             "" -tls1_2
    echo

    echo "Profile C - strict hybrid (port $C)"
    if [ "$name" = "caddy" ]; then
        echo "  (not possible in Caddy: runs the closest config, hybrid ML-KEM-768 only)"
        expect "SecP384r1MLKEM1024 client rejected (not in Caddy)" "$C" REJECT        "" -groups SecP384r1MLKEM1024
        expect "MLKEM1024 client rejected (not in Caddy)"     "$C" REJECT             "" -groups MLKEM1024
        expect "browser-like client accepted (ML-KEM-768)"    "$C" X25519MLKEM768     ecdsa_secp384r1_sha384 -groups X25519MLKEM768:X25519
    else
        expect "SecP384r1MLKEM1024 client accepted"           "$C" SecP384r1MLKEM1024 ecdsa_secp384r1_sha384 -groups SecP384r1MLKEM1024
        expect "$c_pure_label"                                "$C" "$c_pure"          "$c_pure_sig" -groups MLKEM1024
        expect "browser-like client (X25519MLKEM768) rejected" "$C" REJECT            "" -groups X25519MLKEM768:X25519
    fi
    expect "classical P-384 client rejected"                  "$C" REJECT             "" -groups secp384r1
    expect "TLS 1.2 client rejected"                          "$C" REJECT             "" -tls1_2
    echo

    if [ "$name" = "traefik" ]; then
        echo "Traefik - clients without SNI get the default options (sniStrict)"
        expect "client without SNI rejected"                  "$A" REJECT             "" -noservername
        echo
    fi

    echo "Profile D - CNSA 2.0 target (port $D)"
    HOST=$HOST_D
    if [ "$name" = "traefik" ]; then
        expect "SecP384r1MLKEM1024 + ML-DSA-87 certificate"   "$D" SecP384r1MLKEM1024 mldsa87 -groups SecP384r1MLKEM1024
        expect "$d_fallback_label"                            "$D" "$d_fallback"      "$d_fallback_sig" -groups SecP384r1MLKEM1024 -sigalgs ecdsa_secp384r1_sha384
        expect "pure MLKEM1024 client rejected (not in Go)"   "$D" REJECT             "" -groups MLKEM1024
        expect "browser-like client (X25519MLKEM768) rejected" "$D" REJECT            "" -groups X25519MLKEM768:X25519
    elif [ "$name" = "caddy" ]; then
        echo "  (ML-KEM-1024 not possible in Caddy: ML-DSA certificate with hybrid ML-KEM-768)"
        expect "X25519MLKEM768 + ML-DSA-87 certificate"       "$D" X25519MLKEM768     mldsa87 -groups X25519MLKEM768
        expect "$d_fallback_label"                            "$D" "$d_fallback"      "$d_fallback_sig" -groups X25519MLKEM768 -sigalgs ecdsa_secp384r1_sha384
        expect "MLKEM1024 client rejected (not in Caddy)"     "$D" REJECT             "" -groups MLKEM1024
        expect "classical X25519 client rejected"             "$D" REJECT             "" -groups X25519
        expect "default client gets ML-DSA-87"                "$D" X25519MLKEM768     mldsa87
    else
        expect "MLKEM1024 + ML-DSA-87 certificate"            "$D" MLKEM1024          mldsa87 -groups MLKEM1024
        expect "$d_fallback_label"                            "$D" "$d_fallback"      "$d_fallback_sig" -groups MLKEM1024 -sigalgs ecdsa_secp384r1_sha384
        expect "hybrid SecP384r1MLKEM1024 rejected"           "$D" REJECT             "" -groups SecP384r1MLKEM1024
    fi
    [ "$name" = "caddy" ] || expect "default client rejected" "$D" REJECT             ""
    HOST=$HOST_ABC
    echo

    # NGINX ($ssl_curve), HAProxy (ssl_fc_curve) and Caddy (.Req.TLS.CurveID in a template) report the
    # negotiated group: the status page must show it.
    if [ "$name" = "nginx" ] || [ "$name" = "haproxy" ] || [ "$name" = "caddy" ]; then
        echo "Status page reports the negotiated group"
        page_shows "Profile A page shows X25519 for a classical client"   "$A" "negotiated <code>X25519</code>" -groups X25519
        page_shows "Profile B page shows X25519MLKEM768"                  "$B" "negotiated <code>X25519MLKEM768</code>" -groups X25519MLKEM768
        d_group=MLKEM1024; [ "$name" = "caddy" ] && d_group=X25519MLKEM768
        HOST=$HOST_D; page_shows "Profile D page shows $d_group"          "$D" "negotiated <code>$d_group</code>" -groups $d_group; HOST=$HOST_ABC
        echo
    fi

    # Traefik passes no TLS details to the page backend: check that each port reaches it with its profile.
    if [ "$name" = "traefik" ]; then
        echo "Status page served through Traefik with the right profile"
        page_shows "Profile A page"                                       "$A" "Profile <span>A</span>"
        page_shows "Profile B page says post-quantum"                     "$B" "kx-pq"
        HOST=$HOST_D; page_shows "Profile D page (second instance)"      "$D" "Profile <span>D</span>" -groups SecP384r1MLKEM1024; HOST=$HOST_ABC
        echo
    fi
}

echo "PQC test matrix (client: $(openssl version | cut -d' ' -f1-2))"
echo

only=${1:-}
for p in $PRODUCTS; do
    name=${p%%:*}; rest=${p#*:}; host=${rest%%:*}; rest=${rest#*:}; port=${rest%%:*}
    host_d=""; [ "$rest" = "$port" ] || host_d=${rest#*:}
    [ -z "$only" ] || [ "$only" = "$name" ] || continue
    matrix "$name" "$host" "$port" $host_d
done

echo "Result: $pass passed, $fail failed"
exit "$fail"
