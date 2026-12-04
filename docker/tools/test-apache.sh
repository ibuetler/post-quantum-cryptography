#!/bin/sh
# Handshake test matrix for the Apache PQC profiles (recommendations/apache.md).
# Every case checks the expected outcome: the negotiated group, or a rejected handshake.
# Exit code is the number of failed cases.
set -u

HOST=${HOST:-apache}
CAFILE=${CAFILE:-/pki/ca-bundle.crt}
PORT_A=${PORT_A:-9443}
PORT_B=${PORT_B:-9444}
PORT_C=${PORT_C:-9445}
PORT_D=${PORT_D:-9446}
# Signature algorithms Chrome offers, in Chrome's order
BROWSER_SIGALGS=ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256:rsa_pkcs1_sha256:ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pkcs1_sha384:rsa_pss_rsae_sha512:rsa_pkcs1_sha512

pass=0; fail=0

# expect <label> <port> <expected group | REJECT> [expected signature type] -- [s_client args]
expect() {
    label=$1; port=$2; want=$3; sig=$4; shift 4
    out=$(echo | timeout 10 openssl s_client -connect "$HOST:$port" -servername pqc.test \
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
    if [ $ok = 1 ]; then pass=$((pass+1)); r="PASS"; else fail=$((fail+1)); r="FAIL"; fi
    printf '%-4s  %-58s  %s\n' "$r" "$label" "$got"
}

echo "Apache PQC test matrix against $HOST (client: $(openssl version | cut -d' ' -f1-2))"
echo

echo "Profile A - compatible (port $PORT_A)"
expect "browser-like client gets hybrid X25519MLKEM768"  "$PORT_A" X25519MLKEM768     "" -groups X25519MLKEM768:X25519
expect "default client gets hybrid X25519MLKEM768"       "$PORT_A" X25519MLKEM768     ""
expect "CNSA hybrid client gets SecP384r1MLKEM1024"      "$PORT_A" SecP384r1MLKEM1024 "" -groups SecP384r1MLKEM1024
expect "classical TLS 1.3 client falls back to X25519"   "$PORT_A" X25519             "" -groups X25519
expect "browser signature list accepted (RSA-PSS SHA-256)" "$PORT_A" X25519MLKEM768   rsa_pss_rsae_sha256 -groups X25519MLKEM768:X25519 -sigalgs "$BROWSER_SIGALGS"
expect "RSA-only client gets the RSA-3072 certificate"   "$PORT_A" X25519MLKEM768     rsa_pss_rsae_sha256 -sigalgs rsa_pss_rsae_sha256
expect "PKCS#1 v1.5-only client rejected"                "$PORT_A" REJECT             "" -sigalgs rsa_pkcs1_sha256:rsa_pkcs1_sha384
expect "ECDSA P-256-only client rejected"                "$PORT_A" REJECT             "" -sigalgs ecdsa_secp256r1_sha256
expect "TLS 1.2 client rejected"                         "$PORT_A" REJECT             "" -tls1_2
echo

echo "Profile B - post-quantum for browsers (port $PORT_B)"
expect "browser-like client gets hybrid X25519MLKEM768"  "$PORT_B" X25519MLKEM768     "" -groups X25519MLKEM768:X25519
expect "default client gets hybrid X25519MLKEM768"       "$PORT_B" X25519MLKEM768     ""
expect "CNSA hybrid client gets SecP384r1MLKEM1024"      "$PORT_B" SecP384r1MLKEM1024 "" -groups SecP384r1MLKEM1024
expect "classical X25519 client rejected"                "$PORT_B" REJECT             "" -groups X25519
expect "classical P-256/P-384 client rejected"           "$PORT_B" REJECT             "" -groups secp256r1:secp384r1
expect "browser signature list gets ECDSA P-384/SHA-384" "$PORT_B" X25519MLKEM768    ecdsa_secp384r1_sha384 -groups X25519MLKEM768:X25519 -sigalgs "$BROWSER_SIGALGS"
expect "RSA-PSS SHA-384 client gets the RSA-3072 cert"   "$PORT_B" X25519MLKEM768     rsa_pss_rsae_sha384 -sigalgs rsa_pss_rsae_sha384
expect "RSA-PSS SHA-256-only client rejected"            "$PORT_B" REJECT             "" -sigalgs rsa_pss_rsae_sha256
expect "TLS 1.2 client rejected"                         "$PORT_B" REJECT             "" -tls1_2
echo

echo "Profile C - strict hybrid (port $PORT_C)"
expect "SecP384r1MLKEM1024 client accepted"              "$PORT_C" SecP384r1MLKEM1024 ecdsa_secp384r1_sha384 -groups SecP384r1MLKEM1024
expect "MLKEM1024 client accepted"                       "$PORT_C" MLKEM1024          ecdsa_secp384r1_sha384 -groups MLKEM1024
expect "browser-like client (X25519MLKEM768) rejected"   "$PORT_C" REJECT             "" -groups X25519MLKEM768:X25519
expect "classical P-384 client rejected"                 "$PORT_C" REJECT             "" -groups secp384r1
expect "TLS 1.2 client rejected"                         "$PORT_C" REJECT             "" -tls1_2
echo

echo "Profile D - CNSA 2.0 target (port $PORT_D)"
expect "MLKEM1024 + ML-DSA-87 certificate"               "$PORT_D" MLKEM1024          mldsa87 -groups MLKEM1024
expect "MLKEM1024 + P-384 fallback certificate"          "$PORT_D" MLKEM1024          ecdsa_secp384r1_sha384 -groups MLKEM1024 -sigalgs ecdsa_secp384r1_sha384
expect "hybrid SecP384r1MLKEM1024 rejected"              "$PORT_D" REJECT             "" -groups SecP384r1MLKEM1024
expect "default client rejected"                         "$PORT_D" REJECT             ""
echo

echo "Result: $pass passed, $fail failed"
exit "$fail"
