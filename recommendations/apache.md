# Apache PQC Recommendations

Copy/paste configurations to enable post-quantum key exchange (ML-KEM) in Apache httpd `mod_ssl`.

> **Tested with:** Apache 2.4.71 + OpenSSL 3.5.9 (official `httpd:2.4` Docker image, Debian 13), 2026-12-04.
> Every profile below was loaded and verified with `openssl s_client` handshakes.
>
> **Try it locally:** `docker compose up -d --build` in the repo root starts all three profiles
> (ports 8443, 8444, 8445) with a self-signed lab PKI; `docker compose run --rm test` runs the
> handshake test matrix. Lab config: [`docker/apache/pqc-profiles.conf`](../docker/apache/pqc-profiles.conf).
> See [Local PQC lab](../README.md#local-pqc-lab).

| Profile | Use for | Key exchange | Clients |
|---------|---------|--------------|---------|
| [A – Compatible](#profile-a--compatible-public-websites) | Public websites | TLS 1.3 only; hybrid `X25519MLKEM768` first, classical fallback | All current browsers; TLS 1.2-only clients fail |
| [B – Strict, hybrid](#profile-b--strict-cnsa-transitional-hybrid) | Internal / high-assurance, CNSA 2.0 transition | `SecP384r1MLKEM1024`, `MLKEM1024` only | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |
| [C – CNSA 2.0 target](#profile-c--cnsa-20-target-pure-pqc) | Internal, full PQC incl. ML-DSA certificate | `MLKEM1024` only | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |

---

## 1. Check prerequisites

PQC key exchange needs **OpenSSL ≥ 3.5** linked into `mod_ssl`. The Apache version matters less.

```bash
# Which OpenSSL does Apache actually use? (look for "Library: OpenSSL/3.5.x")
grep -h "compiled against" /var/log/apache2/error.log /var/log/httpd/error_log 2>/dev/null | tail -1

# Alternative: inspect the linked library
ldd "$(find /usr/lib* /usr/local -name mod_ssl.so 2>/dev/null | head -1)" | grep -E "libssl|libcrypto"
openssl version

# Does this OpenSSL know the PQC groups? Must list X25519MLKEM768 and SecP384r1MLKEM1024
openssl list -tls-groups
```

The `compiled against` line appears at `LogLevel info` (or `LogLevel ssl:info`) after a restart.
Distributions with OpenSSL 3.5 include Debian 13 (trixie) and the official `httpd:2.4` image.

---

## 2. Profiles

Save **one** profile as a drop-in file. Settings in the global context are inherited by all
`<VirtualHost>` blocks (verified), unless a vhost sets the same directive itself.

- Debian/Ubuntu: `/etc/apache2/conf-available/pqc-tls.conf`, then `a2enmod ssl && a2enconf pqc-tls`
- RHEL/Fedora: `/etc/httpd/conf.d/pqc-tls.conf`
- Docker `httpd:2.4`: `conf/extra/pqc-tls.conf` plus `Include conf/extra/pqc-tls.conf` in `httpd.conf`

> **Remove conflicting settings first:** any `SSLProtocol`, `SSLCipherSuite`,
> `SSLOpenSSLConfCmd Curves|Groups|ECDHParameters` or `SSLOpenSSLConfCmd SignatureAlgorithms`
> inside your vhosts overrides the drop-in for that vhost.
>
> ```bash
> grep -rnE "SSLProtocol|SSLCipherSuite|SSLOpenSSLConfCmd" /etc/apache2 /etc/httpd 2>/dev/null
> ```

### Profile A – Compatible (public websites)

TLS 1.3 only. Hybrid ML-KEM for every client that supports it (current Chrome, Edge, Firefox, Safari,
curl/OpenSSL ≥ 3.5), classical ECDHE for TLS 1.3 clients without ML-KEM. Safe for public sites today:
every current browser speaks TLS 1.3.

TLS 1.2 is off on purpose. The ML-KEM key exchange exists only in TLS 1.3, so a TLS 1.2 connection is
always classical. Only clients that cannot do TLS 1.3 at all fail, mainly very old operating systems,
Java 8 before update 261 and old embedded devices. If you must serve them, see
[Legacy exception: TLS 1.2](#legacy-exception-tls-12).

```apache
# /etc/apache2/conf-available/pqc-tls.conf  — Profile A: compatible
# Requires mod_ssl linked against OpenSSL >= 3.5

# TLS 1.3 only: ML-KEM key exchange exists only in TLS 1.3
SSLProtocol             -all +TLSv1.3

# Key exchange: PQC hybrids first, classical fallback.
# X25519MLKEM768     = what browsers send today
# SecP384r1MLKEM1024 = CNSA 2.0-strength hybrid for clients that offer it
SSLOpenSSLConfCmd       Groups X25519MLKEM768:SecP384r1MLKEM1024:X25519:secp384r1:secp256r1

# TLS 1.3 cipher suites
SSLCipherSuite          TLSv1.3 TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256

SSLHonorCipherOrder     off
SSLSessionTickets       off
```

Vhost (ECDSA P-384 certificate, optional RSA-3072 certificate for clients without ECDSA):

```apache
<VirtualHost *:443>
    ServerName example.com
    SSLEngine on

    SSLCertificateFile    /etc/ssl/example.com/server-p384.crt
    SSLCertificateKeyFile /etc/ssl/example.com/server-p384.key

    # Optional second certificate for clients without ECDSA support
    SSLCertificateFile    /etc/ssl/example.com/server-rsa3072.crt
    SSLCertificateKeyFile /etc/ssl/example.com/server-rsa3072.key
</VirtualHost>
```

Tested result:

| Client | Negotiated |
|--------|-----------|
| OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768`, `TLS_AES_256_GCM_SHA384` |
| Classical TLS 1.3 client (`-groups X25519`) | TLS 1.3, `X25519` (fallback works) |
| RSA-only TLS 1.3 client (`-sigalgs rsa_pss_rsae_sha256`) | TLS 1.3, `X25519MLKEM768`, RSA-3072 certificate |
| TLS 1.2 client | Rejected (protocol version) |

#### Legacy exception: TLS 1.2

Not recommended. Use only for a documented list of clients that cannot do TLS 1.3, on a separate vhost
if possible, and record it in the mitigation plan (NSA PP-26-4956, action 2). These connections never get
post-quantum key exchange. Add to Profile A:

```apache
# LEGACY EXCEPTION — TLS 1.2 without post-quantum protection
SSLProtocol             -all +TLSv1.2 +TLSv1.3
# TLS 1.2 cipher suites (ECDHE only, AEAD only)
SSLCipherSuite          ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305
```

Tested earlier with this exception: TLS 1.2 clients negotiated `ECDHE-ECDSA-AES256-GCM-SHA384`
(`ECDHE-RSA-AES256-GCM-SHA384` with the RSA certificate).

### Profile B – Strict CNSA transitional (hybrid)

TLS 1.3 only, ML-KEM-1024 based key exchange only, AES-256 / SHA-384 only, classical P-384
certificate. Matches CNSA 2.0 key establishment and CNSA 1.0 authentication.
**Browsers cannot connect** (they do not offer ML-KEM-1024). Use for internal services, APIs and
service-to-service traffic where you control the clients.

```apache
# /etc/apache2/conf-available/pqc-tls.conf  — Profile B: strict, hybrid
# Requires mod_ssl linked against OpenSSL >= 3.5

SSLProtocol             -all +TLSv1.3

# Key exchange: ML-KEM-1024 only (hybrid with P-384 preferred, pure ML-KEM-1024 accepted)
SSLOpenSSLConfCmd       Groups SecP384r1MLKEM1024:MLKEM1024

SSLCipherSuite          TLSv1.3 TLS_AES_256_GCM_SHA384

# Certificate signatures: P-384 / RSA-PSS with SHA-384 only
SSLOpenSSLConfCmd       SignatureAlgorithms ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pss_pss_sha384

SSLSessionTickets       off
```

Vhost:

```apache
<VirtualHost *:443>
    ServerName internal.example.com
    SSLEngine on
    SSLCertificateFile    /etc/ssl/internal/server-p384.crt
    SSLCertificateKeyFile /etc/ssl/internal/server-p384.key
</VirtualHost>
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` | OK, `SecP384r1MLKEM1024` |
| `-groups MLKEM1024` | OK, `MLKEM1024` |
| OpenSSL 3.5 default, `X25519MLKEM768`, `secp384r1` | Rejected (handshake failure) |
| TLS 1.2 | Rejected (protocol version) |

### Profile C – CNSA 2.0 target (pure PQC)

Pure `MLKEM1024` key exchange **and** an ML-DSA-87 certificate. A P-384 certificate is configured
alongside so clients that cannot verify ML-DSA still authenticate classically.
**Browsers cannot connect.** ML-DSA certificates are not yet accepted by browsers or public CAs:
use a private CA.

```apache
# /etc/apache2/conf-available/pqc-tls.conf  — Profile C: CNSA 2.0 target
# Requires mod_ssl linked against OpenSSL >= 3.5

SSLProtocol             -all +TLSv1.3
SSLOpenSSLConfCmd       Groups MLKEM1024
SSLCipherSuite          TLSv1.3 TLS_AES_256_GCM_SHA384

# ML-DSA-87 preferred, ECDSA P-384 as fallback
SSLOpenSSLConfCmd       SignatureAlgorithms mldsa87:ecdsa_secp384r1_sha384

SSLSessionTickets       off
```

Vhost with both certificates (Apache picks the one matching the client's signature algorithms):

```apache
<VirtualHost *:443>
    ServerName internal.example.com
    SSLEngine on

    SSLCertificateFile    /etc/ssl/internal/server-mldsa87.crt
    SSLCertificateKeyFile /etc/ssl/internal/server-mldsa87.key

    SSLCertificateFile    /etc/ssl/internal/server-p384.crt
    SSLCertificateKeyFile /etc/ssl/internal/server-p384.key
</VirtualHost>
```

For a strictly pure-PQC server, remove the P-384 certificate and `ecdsa_secp384r1_sha384`.

Tested result:

| Client | Result |
|--------|--------|
| `-groups MLKEM1024` | OK, `MLKEM1024`, signature `mldsa87` |
| `-groups MLKEM1024 -sigalgs ecdsa_secp384r1_sha384` | OK, `MLKEM1024`, signature `ecdsa_secp384r1_sha384` (P-384 cert) |
| OpenSSL 3.5 default, `SecP384r1MLKEM1024` | Rejected (handshake failure) |

---

## 3. Certificates

Generate a key and CSR for your CA (production), or a self-signed certificate (testing).
All commands need OpenSSL ≥ 3.5 for ML-DSA.

**ECDSA P-384** (Profiles A, B, C):

```bash
# Key + CSR for your CA
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:secp384r1 -sha384 -nodes \
  -keyout server-p384.key -out server-p384.csr \
  -subj "/CN=example.com" -addext "subjectAltName=DNS:example.com"

# Self-signed, for testing
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:secp384r1 -sha384 -nodes -days 365 \
  -keyout server-p384.key -out server-p384.crt \
  -subj "/CN=example.com" -addext "subjectAltName=DNS:example.com" \
  -addext "basicConstraints=critical,CA:FALSE"
```

**RSA 3072** (optional fallback in Profile A):

```bash
openssl req -new -newkey rsa:3072 -sha384 -nodes \
  -keyout server-rsa3072.key -out server-rsa3072.csr \
  -subj "/CN=example.com" -addext "subjectAltName=DNS:example.com"
```

**ML-DSA-87** (Profile C, private CA only):

```bash
# Key + CSR for your private CA
openssl req -new -newkey mldsa87 -nodes \
  -keyout server-mldsa87.key -out server-mldsa87.csr \
  -subj "/CN=internal.example.com" -addext "subjectAltName=DNS:internal.example.com"

# Self-signed, for testing
openssl req -x509 -newkey mldsa87 -nodes -days 365 \
  -keyout server-mldsa87.key -out server-mldsa87.crt \
  -subj "/CN=internal.example.com" -addext "subjectAltName=DNS:internal.example.com" \
  -addext "basicConstraints=critical,CA:FALSE"
```

Protect the keys:

```bash
chmod 600 server-*.key && chown root:root server-*.key
```

---

## 4. Apply

```bash
# Debian / Ubuntu
sudo a2enmod ssl && sudo a2enconf pqc-tls
sudo apachectl configtest && sudo systemctl reload apache2

# RHEL / Fedora
sudo apachectl configtest && sudo systemctl reload httpd
```

> **`configtest` does not validate group names.** It reports `Syntax OK` even for a group OpenSSL
> doesn't know (e.g. on OpenSSL < 3.5). Apache then **fails to start** on reload with:
>
> ```
> [ssl:emerg] AH02407: "SSLOpenSSLConfCmd Groups ..." failed for example.com:443
> [ssl:emerg] AH02312: Fatal error initialising mod_ssl, exiting.
> ```
>
> Run `openssl list -tls-groups` on the server first (step 1), and check the service right after reloading:
>
> ```bash
> sudo systemctl status apache2 httpd 2>/dev/null | grep -E "Active|AH02407|AH02312"
> ```

---

## 5. Verify

Run from a machine with OpenSSL ≥ 3.5 (`openssl version`).

```bash
HOST=example.com

# Profile A: expect "Negotiated TLS1.3 group: X25519MLKEM768"
echo | openssl s_client -connect $HOST:443 -servername $HOST -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Classical client still works (Profile A only)
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups X25519 -brief 2>&1 | grep -E "Protocol|group"

# Profile B: expect "Negotiated TLS1.3 group: SecP384r1MLKEM1024"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups SecP384r1MLKEM1024 -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Profile C: expect "group: MLKEM1024" and "Signature type: mldsa87"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups MLKEM1024 -brief 2>&1 | grep -E "Protocol|Signature type|group"

# Strict profiles must reject classical key exchange: expect "handshake failure"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups X25519 2>&1 | grep -E "alert|group"
```

Without OpenSSL 3.5 locally, use the same image Apache was tested with:

```bash
docker run --rm httpd:2.4 sh -c 'echo | openssl s_client -connect example.com:443 -brief 2>&1 | grep group'
```

In a browser: Chrome/Edge DevTools → **Privacy and security** (or **Security**) panel shows the
key exchange as `X25519MLKEM768`. Firefox: click the padlock → **Connection secure** → **More information**.

Apache cannot log the negotiated group: `mod_ssl` exposes `SSL_PROTOCOL` and `SSL_CIPHER`, but no
key-exchange variable. Verify the group from the client side as above.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| Apache fails to start with `AH02407` / `AH02312`, although `configtest` said `Syntax OK` | OpenSSL < 3.5 (or a typo) — unknown group name | Upgrade OpenSSL / distribution, see [step 1](#1-check-prerequisites); check spelling against `openssl list -tls-groups` |
| Handshake works but group is `X25519` | A vhost overrides `Groups`/`Curves`, or the client has no PQC | `grep -rn SSLOpenSSLConfCmd` in the config; test with `-groups X25519MLKEM768` |
| Browsers fail on Profile B or C | Expected: browsers only offer `X25519MLKEM768` | Use Profile A for anything browsers reach |
| `SSL alert number 40` | No common group, cipher or signature algorithm | Compare client `-groups` / `-sigalgs` with the profile |
| `server certificate is a CA certificate` warning | Self-signed test cert without `basicConstraints=CA:FALSE` | Harmless for testing; use the commands in [step 3](#3-certificates) |
| Larger handshakes / middlebox drops | ML-KEM key shares (and ML-DSA certs) are bigger and may span several packets | Update or bypass broken middleboxes; fall back to Profile A |

---

## References

- [NSA PP-26-4956: Immediate Actions to Push Toward Post-Quantum](../2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf), action 2 (TLS 1.3) and Appendix (CNSA algorithms)
- [Apache mod_ssl: `SSLOpenSSLConfCmd`](https://httpd.apache.org/docs/2.4/mod/mod_ssl.html#sslopensslconfcmd)
- [OpenSSL 3.5 `SSL_CONF_cmd` (Groups, SignatureAlgorithms)](https://docs.openssl.org/3.5/man3/SSL_CONF_cmd/)
- [IETF draft: CNSA 2.0 profile for TLS 1.3](https://datatracker.ietf.org/doc/draft-becker-cnsa2-tls-profile/)
