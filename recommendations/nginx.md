# NGINX PQC Recommendations

Copy/paste configurations to enable post-quantum key exchange (ML-KEM) in NGINX.

> **Tested with:** NGINX 1.31.10 + OpenSSL 3.5.9 (official `nginx:1-alpine` Docker image), 2026-12-04.
> Every profile below was loaded and verified with `openssl s_client` handshakes.
>
> **Try it locally:** `docker compose up -d --build` in the repo root starts all four profiles
> (ports 9453–9456) with a self-signed lab PKI; `docker compose run --rm test nginx` runs the
> handshake test matrix. Lab config: [`docker/nginx/pqc-profiles.conf`](../docker/nginx/pqc-profiles.conf).
> Live: [post-quantum-crypto.hacking-lab.com:9453](https://post-quantum-crypto.hacking-lab.com:9453/).
> See [Local PQC lab](../README.md#local-pqc-lab).

| Profile | Use for | Key exchange | Clients |
|---------|---------|--------------|---------|
| [A – Compatible](#profile-a--compatible-public-websites) | Public websites, all TLS 1.3 clients | Hybrid ML-KEM first, classical fallback | All TLS 1.3 clients; ML-KEM clients get PQ |
| [B – Post-quantum for browsers](#profile-b--post-quantum-for-browsers-public-websites) | Public websites, modern clients | Hybrid `X25519MLKEM768` / `SecP384r1MLKEM1024` only | Current browsers; clients without ML-KEM fail |
| [C – Strict, hybrid](#profile-c--strict-cnsa-transitional-hybrid) | Internal / high-assurance, CNSA 2.0 transition | `SecP384r1MLKEM1024`, `MLKEM1024` only | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |
| [D – CNSA 2.0 target](#profile-d--cnsa-20-target-pure-pqc) | Internal, full PQC incl. ML-DSA certificate | `MLKEM1024` only | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |

The profiles are the same as for [Apache](apache.md); only the directive names differ:

| Setting | Apache | NGINX |
|---------|--------|-------|
| Protocols | `SSLProtocol -all +TLSv1.3` | `ssl_protocols TLSv1.3;` |
| Key exchange groups | `SSLOpenSSLConfCmd Groups …` | `ssl_ecdh_curve …;` |
| TLS 1.3 cipher suites | `SSLCipherSuite TLSv1.3 …` | `ssl_conf_command Ciphersuites …;` |
| Signature algorithms | `SSLOpenSSLConfCmd SignatureAlgorithms …` | `ssl_conf_command SignatureAlgorithms …;` |
| Certificates | `SSLCertificateFile` / `SSLCertificateKeyFile` | `ssl_certificate` / `ssl_certificate_key` |
| Server cipher order | `SSLHonorCipherOrder` | `ssl_prefer_server_ciphers` |
| Session tickets | `SSLSessionTickets` | `ssl_session_tickets` |
| Negotiated group (logging) | not available | `$ssl_curve` |

---

## 1. Check prerequisites

PQC key exchange needs **OpenSSL ≥ 3.5** at runtime. NGINX itself needs ≥ 1.19.4 for `ssl_conf_command`
(1.21.5 for `$ssl_curve`); every current release qualifies.

```bash
# Which OpenSSL was NGINX built with, and which does it run with?
# Look for "built with OpenSSL 3.5.x" (and, if present, "running with OpenSSL 3.5.x")
nginx -V 2>&1 | grep -i openssl

# Does this OpenSSL know the PQC groups? Must list X25519MLKEM768 and SecP384r1MLKEM1024
openssl list -tls-groups
```

Distributions with OpenSSL 3.5 include Debian 13 (trixie) and Alpine ≥ 3.22, and so the official
`nginx:1` and `nginx:1-alpine` images.

---

## 2. Profiles

Put **one** profile's `ssl_*` lines in the `http {}` context, for example as
`/etc/nginx/conf.d/pqc-tls.conf` (included in `http {}` by the default `nginx.conf` on Debian, RHEL and
the Docker images). Every `server {}` inherits them, unless it sets the same directive itself.

> **Two NGINX pitfalls (both verified):**
>
> 1. **`ssl_conf_command` is inherited all-or-nothing.** As soon as a `server {}` block has one
>    `ssl_conf_command` of its own, it inherits **none** of the `ssl_conf_command` lines from `http {}`
>    (for example `SignatureAlgorithms`). Repeat all of them in that server, or keep them in `http {}` only.
>    That's also why the profiles set the groups with `ssl_ecdh_curve` instead of `ssl_conf_command Groups`:
>    `ssl_ecdh_curve` is inherited on its own.
> 2. **Protocols and groups come from the default server of each `listen` address.** With several
>    `server {}` blocks on the same IP and port (name-based virtual hosts), the handshake uses
>    `ssl_protocols` and `ssl_ecdh_curve` of the default server, whatever SNI name the client sends.
>    Set them once in `http {}`, or identically in every server on that port.
>
> Find settings that override the drop-in:
>
> ```bash
> grep -rnE "ssl_protocols|ssl_ecdh_curve|ssl_conf_command|ssl_ciphers" /etc/nginx 2>/dev/null
> ```

### Profile A – Compatible (public websites)

TLS 1.3 only. Hybrid ML-KEM for every client that supports it (current Chrome, Edge, Firefox, Safari,
curl/OpenSSL ≥ 3.5), classical ECDHE for TLS 1.3 clients without ML-KEM. The safe first step for public
sites: nobody who speaks TLS 1.3 is locked out, and every modern client already gets post-quantum key
exchange. Log `$ssl_curve` (see [Verify](#5-verify)); once the classical groups no longer show up, move to
[Profile B](#profile-b--post-quantum-for-browsers-public-websites).

TLS 1.2 is off on purpose: the ML-KEM key exchange exists only in TLS 1.3. If you must serve clients
without TLS 1.3, see [Legacy exception: TLS 1.2](#legacy-exception-tls-12).

```nginx
# /etc/nginx/conf.d/pqc-tls.conf  — Profile A: compatible  (http {} context)
# Requires NGINX running with OpenSSL >= 3.5

# TLS 1.3 only: ML-KEM key exchange exists only in TLS 1.3
ssl_protocols             TLSv1.3;

# Key exchange groups (despite the name, this sets all TLS 1.3 groups), in preference order.
# X25519MLKEM768     = what browsers send today
# SecP384r1MLKEM1024 = CNSA 2.0-strength hybrid for clients that offer it
# X25519, secp384r1, secp256r1 = classical, for clients without ML-KEM (no PQ protection)
ssl_ecdh_curve            X25519MLKEM768:SecP384r1MLKEM1024:X25519:secp384r1:secp256r1;

# TLS 1.3 cipher suites (ssl_ciphers only applies to TLS 1.2 and below)
ssl_conf_command          Ciphersuites TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256;

# Handshake signatures: ECDSA P-384 and RSA-PSS only (no PKCS#1 v1.5, no SHA-1, no SHA-224).
# Not post-quantum: browsers cannot verify ML-DSA yet.
ssl_conf_command          SignatureAlgorithms ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pss_rsae_sha512:rsa_pss_rsae_sha256;

ssl_prefer_server_ciphers off;
ssl_session_tickets       off;
```

Server (ECDSA P-384 certificate, optional RSA-3072 certificate for clients without ECDSA):

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name example.com;

    ssl_certificate     /etc/ssl/example.com/server-p384.crt;
    ssl_certificate_key /etc/ssl/example.com/server-p384.key;

    # Optional second certificate for clients without ECDSA support
    ssl_certificate     /etc/ssl/example.com/server-rsa3072.crt;
    ssl_certificate_key /etc/ssl/example.com/server-rsa3072.key;
}
```

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client (`-groups X25519MLKEM768:X25519`) | TLS 1.3, `X25519MLKEM768` |
| OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768`, `TLS_AES_256_GCM_SHA384` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Classical TLS 1.3 client (`-groups X25519`) | TLS 1.3, `X25519` (fallback, no PQ protection) |
| Chrome's signature list (ECDSA P-256 first, then RSA-PSS SHA-256, …) | TLS 1.3, `rsa_pss_rsae_sha256` with the RSA-3072 certificate (client order wins) |
| RSA-only TLS 1.3 client (`-sigalgs rsa_pss_rsae_sha256`) | TLS 1.3, `X25519MLKEM768`, RSA-3072 certificate |
| PKCS#1 v1.5-only or ECDSA P-256-only client | Rejected (handshake failure) |
| TLS 1.2 client | Rejected (protocol version) |

#### Legacy exception: TLS 1.2

Not recommended. These connections get **no post-quantum protection**: TLS 1.2 cannot use ML-KEM.
Use it only for a documented list of clients, on a separate `listen` address if possible, and record it in
the mitigation plan (NSA PP-26-4956, action 2). Only works together with Profile A's classical groups:

```nginx
# LEGACY EXCEPTION — TLS 1.2, always classical (needs Profile A's classical groups)
ssl_protocols             TLSv1.2 TLSv1.3;
ssl_ciphers               ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305;
```

Tested with this exception: TLS 1.2 clients negotiated `ECDHE-ECDSA-AES256-GCM-SHA384`
(`ECDHE-RSA-AES256-GCM-SHA384` with RSA-PSS and the RSA certificate), while ML-KEM clients still got
`X25519MLKEM768` over TLS 1.3. Old TLS 1.2 clients that cannot do RSA-PSS also need
`rsa_pkcs1_sha384:rsa_pkcs1_sha256` added to `SignatureAlgorithms`.

### Profile B – Post-quantum for browsers (public websites)

TLS 1.3 with **post-quantum key exchange only**. The allowed groups are the hybrids `X25519MLKEM768`
(what browsers send) and `SecP384r1MLKEM1024`, so every connection that succeeds is post-quantum.
There is no classical fallback: this is [Profile A](#profile-a--compatible-public-websites) without
the classical groups.

Clients that connect: current Chrome, Edge and Firefox, Safari on iOS/macOS 26, curl and other tools
built on OpenSSL ≥ 3.5, and Go ≥ 1.24 programs. Clients that fail: older browser versions, macOS's system
`curl` (LibreSSL), OpenSSL < 3.5, and many crawlers, monitoring probes and API clients. Check your traffic
(`$ssl_curve` in the access log under Profile A) before you deploy this on a public site.

```nginx
# /etc/nginx/conf.d/pqc-tls.conf  — Profile B: post-quantum for browsers  (http {} context)
# Requires NGINX running with OpenSSL >= 3.5

ssl_protocols             TLSv1.3;

# Key exchange: post-quantum hybrids only, no classical fallback.
ssl_ecdh_curve            X25519MLKEM768:SecP384r1MLKEM1024;

ssl_conf_command          Ciphersuites TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256;

# Handshake signatures: SHA-384 only, ECDSA P-384 or RSA-PSS. Every current browser offers both.
ssl_conf_command          SignatureAlgorithms ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384;

ssl_prefer_server_ciphers off;
ssl_session_tickets       off;
```

Server: as in Profile A (P-384 certificate, optional RSA-3072).

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client (`-groups X25519MLKEM768:X25519`) | TLS 1.3, `X25519MLKEM768` |
| OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768`, `TLS_AES_256_GCM_SHA384` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Chrome's signature list (ECDSA P-256 first, then RSA-PSS SHA-256, …) | TLS 1.3, `ecdsa_secp384r1_sha384` with the P-384 certificate |
| RSA-PSS SHA-384 client (`-sigalgs rsa_pss_rsae_sha384`) | TLS 1.3, `X25519MLKEM768`, RSA-3072 certificate |
| RSA-PSS SHA-256-only client (`-sigalgs rsa_pss_rsae_sha256`) | Rejected (handshake failure) |
| Classical client (`-groups X25519`, `secp256r1:secp384r1`) | Rejected (handshake failure) |
| TLS 1.2 client | Rejected (protocol version) |

### Profile C – Strict CNSA transitional (hybrid)

TLS 1.3 only, ML-KEM-1024 based key exchange only, AES-256 / SHA-384 only, classical P-384
certificate. Matches CNSA 2.0 key establishment and CNSA 1.0 authentication.
**Browsers cannot connect** (they do not offer ML-KEM-1024). Use for internal services, APIs and
service-to-service traffic where you control the clients.

```nginx
# /etc/nginx/conf.d/pqc-tls.conf  — Profile C: strict, hybrid  (http {} context)
# Requires NGINX running with OpenSSL >= 3.5

ssl_protocols             TLSv1.3;

# Key exchange: ML-KEM-1024 only (hybrid with P-384 preferred, pure ML-KEM-1024 accepted)
ssl_ecdh_curve            SecP384r1MLKEM1024:MLKEM1024;

ssl_conf_command          Ciphersuites TLS_AES_256_GCM_SHA384;

# Certificate signatures: P-384 / RSA-PSS with SHA-384 only
ssl_conf_command          SignatureAlgorithms ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pss_pss_sha384;

ssl_session_tickets       off;
```

Server:

```nginx
server {
    listen 443 ssl;
    server_name internal.example.com;
    ssl_certificate     /etc/ssl/internal/server-p384.crt;
    ssl_certificate_key /etc/ssl/internal/server-p384.key;
}
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` | OK, `SecP384r1MLKEM1024` |
| `-groups MLKEM1024` | OK, `MLKEM1024` |
| OpenSSL 3.5 default, `X25519MLKEM768`, `secp384r1` | Rejected (handshake failure) |
| TLS 1.2 | Rejected (protocol version) |

### Profile D – CNSA 2.0 target (pure PQC)

Pure `MLKEM1024` key exchange **and** an ML-DSA-87 certificate. A P-384 certificate is configured
alongside so clients that cannot verify ML-DSA still authenticate classically.
**Browsers cannot connect.** ML-DSA certificates are not yet accepted by browsers or public CAs:
use a private CA.

```nginx
# /etc/nginx/conf.d/pqc-tls.conf  — Profile D: CNSA 2.0 target  (http {} context)
# Requires NGINX running with OpenSSL >= 3.5

ssl_protocols             TLSv1.3;
ssl_ecdh_curve            MLKEM1024;
ssl_conf_command          Ciphersuites TLS_AES_256_GCM_SHA384;

# ML-DSA-87 preferred, ECDSA P-384 as fallback
ssl_conf_command          SignatureAlgorithms mldsa87:ecdsa_secp384r1_sha384;

ssl_session_tickets       off;
```

Server with both certificates (OpenSSL serves the one matching the client's signature algorithms):

```nginx
server {
    listen 443 ssl;
    server_name internal.example.com;

    ssl_certificate     /etc/ssl/internal/server-mldsa87.crt;
    ssl_certificate_key /etc/ssl/internal/server-mldsa87.key;

    ssl_certificate     /etc/ssl/internal/server-p384.crt;
    ssl_certificate_key /etc/ssl/internal/server-p384.key;
}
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

The same certificates as for Apache: see [Apache recommendations, step 3](apache.md#3-certificates)
for the ECDSA P-384, RSA 3072 and ML-DSA-87 key and CSR commands (OpenSSL ≥ 3.5 for ML-DSA).
NGINX reads keys before dropping privileges, so the key files can stay `root:root` with mode `600`.

---

## 4. Apply

```bash
sudo nginx -t && sudo systemctl reload nginx
```

Docker: `docker exec <container> nginx -t && docker exec <container> nginx -s reload`.

Unlike Apache's `configtest`, **`nginx -t` checks the TLS values against OpenSSL**: an unknown group
(for example on OpenSSL < 3.5, or a typo) or signature algorithm fails the test, and the running server
keeps its old configuration:

```
nginx: [emerg] SSL_CTX_set1_curves_list("X25519MLKEM786") failed
nginx: [emerg] SSL_CONF_cmd("SignatureAlgorithms", "...") failed (SSL: error:0A000180:SSL routines::bad value...)
```

---

## 5. Verify

Run from a machine with OpenSSL ≥ 3.5 (`openssl version`).

```bash
HOST=example.com

# Profiles A and B: expect "Negotiated TLS1.3 group: X25519MLKEM768"
echo | openssl s_client -connect $HOST:443 -servername $HOST -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Profile C: expect "Negotiated TLS1.3 group: SecP384r1MLKEM1024"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups SecP384r1MLKEM1024 -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Profile D: expect "group: MLKEM1024" and "Signature type: mldsa87"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups MLKEM1024 -brief 2>&1 | grep -E "Protocol|Signature type|group"

# Profiles B, C, D must reject classical key exchange: expect "handshake failure"
# (Profile A connects with X25519 instead: that's its classical fallback)
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups X25519 2>&1 | grep -E "alert|group"
```

Without OpenSSL 3.5 locally, use the same image NGINX was tested with:

```bash
docker run --rm nginx:1-alpine sh -c 'curl -sv https://example.com/ -o /dev/null 2>&1 | grep -E "SSL connection|group"'
```

**Server side, unlike Apache:** NGINX knows the negotiated group. Log it to see how many clients are
post-quantum, and whether Profile A's classical fallback is still needed:

```nginx
# http {} context
log_format pqc '$remote_addr [$time_local] "$request" $status "$http_user_agent" $ssl_protocol $ssl_cipher $ssl_curve';
access_log /var/log/nginx/access.log pqc;
```

```bash
# Share of key exchange groups in the log
awk '{print $NF}' /var/log/nginx/access.log | sort | uniq -c | sort -rn
```

`$ssl_curves` holds the groups the client offered. In a browser: Chrome/Edge DevTools →
**Privacy and security** (or **Security**) shows `X25519MLKEM768`; Firefox: padlock →
**Connection secure** → **More information**.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `nginx -t` fails with `SSL_CTX_set1_curves_list(...) failed` | OpenSSL < 3.5 (or a typo) — unknown group name | Check `nginx -V` and `openssl list -tls-groups`, see [step 1](#1-check-prerequisites) |
| Handshake works but group is `X25519` (log shows `$ssl_curve` = `X25519`) | Client has no ML-KEM (Profile A fallback), or a server block overrides `ssl_ecdh_curve` | `grep -rn ssl_ecdh_curve /etc/nginx`; test with `-groups X25519MLKEM768` |
| Signature algorithms not restricted in one server | That server has its own `ssl_conf_command` and inherits none from `http {}` | Repeat all `ssl_conf_command` lines there, see [pitfalls](#2-profiles) |
| A name-based vhost ignores its own `ssl_ecdh_curve` / `ssl_protocols` | Groups and protocols come from the default server of the `listen` address | Set them in `http {}` or identically in all servers on that port |
| Browsers fail on Profile C or D | Expected: browsers only offer `X25519MLKEM768` | Use Profile A or B for anything browsers reach |
| `SSL alert number 40` | No common group, cipher or signature algorithm | Compare client `-groups` / `-sigalgs` with the profile |
| Larger handshakes / middlebox drops | ML-KEM key shares (and ML-DSA certs) are bigger and may span several packets | Update or bypass broken middleboxes; Profile A lets affected clients fall back to classical |

---

## References

- [NSA PP-26-4956: Immediate Actions to Push Toward Post-Quantum](../2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf), action 2 (TLS 1.3) and Appendix (CNSA algorithms)
- [NGINX `ngx_http_ssl_module`](https://nginx.org/en/docs/http/ngx_http_ssl_module.html): `ssl_ecdh_curve`, `ssl_conf_command`, `$ssl_curve`, `$ssl_curves`
- [OpenSSL 3.5 `SSL_CONF_cmd` (Groups, Ciphersuites, SignatureAlgorithms)](https://docs.openssl.org/3.5/man3/SSL_CONF_cmd/)
- [IETF draft: CNSA 2.0 profile for TLS 1.3](https://datatracker.ietf.org/doc/draft-becker-cnsa2-tls-profile/)
