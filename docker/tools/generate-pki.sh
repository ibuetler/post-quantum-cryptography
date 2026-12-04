#!/bin/sh
# Creates a self-signed lab PKI in $PKI_DIR (default /pki):
#
#   ca-p384.crt / .key        Root CA, ECDSA P-384          (signs P-384 and RSA server certs)
#   ca-mldsa87.crt / .key     Root CA, ML-DSA-87            (signs the ML-DSA-87 server cert)
#   ca-bundle.crt             Both CA certificates, for clients (-CAfile)
#   server-p384.crt / .key    Server cert, ECDSA P-384
#   server-rsa3072.crt / .key Server cert, RSA 3072
#   server-mldsa87.crt / .key Server cert, ML-DSA-87
#
# Idempotent: does nothing if the PKI already exists. Pass --force to recreate it.
# Lab use only. Never use these keys in production.
set -eu

PKI_DIR=${PKI_DIR:-/pki}
SERVER_CN=${SERVER_CN:-pqc.test}
SERVER_SAN=${SERVER_SAN:-DNS:localhost,DNS:pqc.test,DNS:apache,IP:127.0.0.1}
CA_DAYS=${CA_DAYS:-3650}
SERVER_DAYS=${SERVER_DAYS:-365}

mkdir -p "$PKI_DIR"
cd "$PKI_DIR"

if [ "${1:-}" = "--force" ]; then
    echo "pki: --force, removing existing PKI in $PKI_DIR"
    rm -f ./*.crt ./*.key ./*.csr ./*.srl
fi

if [ -f ca-bundle.crt ] && [ -f server-p384.crt ] && [ -f server-mldsa87.crt ] && [ -f server-rsa3072.crt ]; then
    echo "pki: PKI already exists in $PKI_DIR, nothing to do (use --force to recreate)"
    exit 0
fi

echo "pki: $(openssl version)"

# ---------- Root CAs ----------
ca() { # name, keyopts..., subject
    name=$1; subj=$2; shift 2
    openssl req -x509 -nodes -days "$CA_DAYS" "$@" \
        -keyout "$name.key" -out "$name.crt" -subj "$subj" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        -addext "subjectKeyIdentifier=hash" 2>/dev/null
    echo "pki: created $name ($subj)"
}

ca ca-p384    "/O=PQC Lab/CN=PQC Lab Root CA P-384"     -newkey ec -pkeyopt ec_paramgen_curve:secp384r1 -sha384
ca ca-mldsa87 "/O=PQC Lab/CN=PQC Lab Root CA ML-DSA-87" -newkey mldsa87

# ---------- Server certificates ----------
server() { # name, ca, digest-args, keyopts...
    name=$1; ca=$2; digest=$3; shift 3
    openssl req -new -nodes "$@" \
        -keyout "$name.key" -out "$name.csr" -subj "/O=PQC Lab/CN=$SERVER_CN" \
        -addext "subjectAltName=$SERVER_SAN" \
        -addext "basicConstraints=critical,CA:FALSE" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=serverAuth" 2>/dev/null
    # shellcheck disable=SC2086
    openssl x509 -req -in "$name.csr" -CA "$ca.crt" -CAkey "$ca.key" -CAcreateserial \
        -days "$SERVER_DAYS" -copy_extensions copyall $digest \
        -out "$name.crt" 2>/dev/null
    rm -f "$name.csr"
    echo "pki: created $name (signed by $ca)"
}

server server-p384    ca-p384    "-sha384" -newkey ec -pkeyopt ec_paramgen_curve:secp384r1 -sha384
server server-rsa3072 ca-p384    "-sha384" -newkey rsa:3072 -sha384
server server-mldsa87 ca-mldsa87 ""        -newkey mldsa87

cat ca-p384.crt ca-mldsa87.crt > ca-bundle.crt

chmod 644 ./*.crt
chmod 600 ./*.key
rm -f ./*.srl

for c in server-p384 server-rsa3072 server-mldsa87; do
    openssl verify -CAfile ca-bundle.crt "$c.crt" >/dev/null
done
echo "pki: all server certificates verify against ca-bundle.crt"
echo "pki: SAN = $SERVER_SAN"
