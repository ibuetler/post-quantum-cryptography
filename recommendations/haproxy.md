# HAProxy PQC Recommendations

Copy/paste configurations to enable post-quantum key exchange (ML-KEM) for TLS termination in HAProxy.

> **Tested with:** HAProxy 3.2.28 LTS + OpenSSL 3.5.9 (official `haproxy:3.2` Docker image, Debian 13), 2026-12-04.
> Every profile below was loaded and verified with `openssl s_client` handshakes.
>
> **Try it locally:** `docker compose up -d --build` in the repo root starts all four profiles
> (ports 9463–9466) with a self-signed lab PKI; `docker compose run --rm test haproxy` runs the
> handshake test matrix. Lab config: [`docker/haproxy/haproxy.cfg`](../docker/haproxy/haproxy.cfg).
> Live: [post-quantum-crypto.hacking-lab.com:9463](https://post-quantum-crypto.hacking-lab.com:9463/).
> See [Local PQC lab](../README.md#local-pqc-lab).

| Profile | Use for | Key exchange | Clients |
|---------|---------|--------------|---------|
| [A – Compatible](#profile-a--compatible-public-websites) | Public websites, all TLS 1.3 clients | Hybrid ML-KEM first, classical fallback | All TLS 1.3 clients; ML-KEM clients get PQ |
| [B – Post-quantum for browsers](#profile-b--post-quantum-for-browsers-public-websites) | Public websites, modern clients | Hybrid `X25519MLKEM768` / `SecP384r1MLKEM1024` only | Current browsers; clients without ML-KEM fail |
| [C – Strict, hybrid](#profile-c--strict-cnsa-transitional-hybrid) | Internal / high-assurance, CNSA 2.0 transition | `SecP384r1MLKEM1024`, `MLKEM1024` only | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |
| [D – CNSA 2.0 target](#profile-d--cnsa-20-target-pure-pqc) | Internal, full PQC incl. ML-DSA certificate | `MLKEM1024` only | OpenSSL ≥ 3.5 clients with ML-DSA; **browsers fail**, **no classical fallback certificate** |

The profiles are the same as for [Apache](apache.md) and [NGINX](nginx.md); only the names differ.
In HAProxy each setting is a `bind` option, or an `ssl-default-bind-*` line in `global` that every
`bind … ssl` line inherits:

| Setting | Apache | NGINX | HAProxy `global` (default for all binds) | HAProxy `bind` option |
|---------|--------|-------|-------------------------------|-----------------------|
| Protocols | `SSLProtocol -all +TLSv1.3` | `ssl_protocols TLSv1.3;` | `ssl-default-bind-options ssl-min-ver TLSv1.3` | `ssl-min-ver TLSv1.3` |
| Key exchange groups | `SSLOpenSSLConfCmd Groups …` | `ssl_ecdh_curve …;` | `ssl-default-bind-curves …` | `curves …` |
| TLS 1.3 cipher suites | `SSLCipherSuite TLSv1.3 …` | `ssl_conf_command Ciphersuites …;` | `ssl-default-bind-ciphersuites …` | `ciphersuites …` |
| TLS 1.2 ciphers | `SSLCipherSuite …` | `ssl_ciphers …;` | `ssl-default-bind-ciphers …` | `ciphers …` |
| Signature algorithms | `SSLOpenSSLConfCmd SignatureAlgorithms …` | `ssl_conf_command SignatureAlgorithms …;` | `ssl-default-bind-sigalgs …` | `sigalgs …` |
| Certificates | `SSLCertificateFile` / `…KeyFile` | `ssl_certificate` / `…_key` | – | `crt` (one per certificate) |
| Client picks the cipher | `SSLHonorCipherOrder off` | `ssl_prefer_server_ciphers off;` | `ssl-default-bind-options prefer-client-ciphers` | `prefer-client-ciphers` |
| Session tickets off | `SSLSessionTickets off` | `ssl_session_tickets off;` | `ssl-default-bind-options no-tls-tickets` | `no-tls-tickets` |
| Negotiated group (logging) | not available | `$ssl_curve` | – | `%[ssl_fc_curve]` |

---

## 1. Check prerequisites

PQC key exchange needs HAProxy linked against **OpenSSL ≥ 3.5**. The profiles were tested with the
current LTS, 3.2; older branches may lack some of the options or the `ssl_fc_curve` sample fetch.
`haproxy -c` tells you (see [Apply](#4-apply)).

```bash
# Look for "Running on SSL library version : OpenSSL 3.5.x"
haproxy -vv | grep -i "ssl library"

# Does this OpenSSL know the PQC groups? Must list X25519MLKEM768 and SecP384r1MLKEM1024
openssl list -tls-groups
```

The official `haproxy:3.2` image (Debian 13 trixie) ships OpenSSL 3.5. Debian 13 packages qualify as well.
Builds against AWS-LC, wolfSSL or OpenSSL 1.1.1/3.0 (for example older distribution packages) do
not use these OpenSSL group names. Check `haproxy -vv` before you copy a profile.

---

## 2. Profiles

Put **one** profile's lines in the `global` section. Every `bind … ssl` line inherits them, unless it
sets the same option itself (a `bind` option overrides the default, as in the TLS 1.2 exception below).

> **HAProxy pitfall (verified): certificate selection prefers ECDSA.** When several certificates
> match the SNI name, HAProxy picks the ECDSA one whenever the client can use it, and only then RSA.
> It does not follow the client's signature-algorithm order the way OpenSSL does in Apache and NGINX.
> Two consequences:
>
> 1. **Profile A:** Chrome lists ECDSA P-256 first and RSA-PSS SHA-256 second, and the profile allows
>    no P-256 signatures. Apache and NGINX answer with the RSA certificate. HAProxy answers with the
>    P-384 certificate (`ecdsa_secp384r1_sha384`, also on Chrome's list). Both work.
> 2. **Profile D:** an ML-DSA certificate next to an ECDSA one is never served for a matching SNI name.
>    HAProxy only served it when the SNI didn't match and the ML-DSA certificate was the default.
>    So Profile D in HAProxy has **only** the ML-DSA certificate, with no classical fallback.
>    Put clients that need the fallback on a separate `bind` with Profile C.

### Profile A – Compatible (public websites)

TLS 1.3 only. Hybrid ML-KEM for every client that supports it (current Chrome, Edge, Firefox, Safari,
curl/OpenSSL ≥ 3.5), classical ECDHE for TLS 1.3 clients without ML-KEM. This is the safe first step
for public sites: every client that speaks TLS 1.3 can still connect, and every modern client already
gets post-quantum key exchange. Log `ssl_fc_curve` (see [Verify](#5-verify)). Once the classical groups
stop showing up, move to [Profile B](#profile-b--post-quantum-for-browsers-public-websites).

TLS 1.2 is off on purpose: the ML-KEM key exchange exists only in TLS 1.3. If you must serve clients
without TLS 1.3, see [Legacy exception: TLS 1.2](#legacy-exception-tls-12).

```haproxy
# /etc/haproxy/haproxy.cfg  — Profile A: compatible  (global section)
# Requires HAProxy linked against OpenSSL >= 3.5
global
    # TLS 1.3 only (ML-KEM exists only in TLS 1.3), client picks the cipher, no session tickets
    ssl-default-bind-options       ssl-min-ver TLSv1.3 prefer-client-ciphers no-tls-tickets

    # Key exchange groups in preference order.
    # X25519MLKEM768     = what browsers send today
    # SecP384r1MLKEM1024 = CNSA 2.0-strength hybrid for clients that offer it
    # X25519, secp384r1, secp256r1 = classical, for clients without ML-KEM (no PQ protection)
    ssl-default-bind-curves        X25519MLKEM768:SecP384r1MLKEM1024:X25519:secp384r1:secp256r1

    # TLS 1.3 cipher suites (ssl-default-bind-ciphers only applies to TLS 1.2 and below)
    ssl-default-bind-ciphersuites  TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256

    # Handshake signatures: ECDSA P-384 and RSA-PSS only (no PKCS#1 v1.5, no SHA-1, no SHA-224).
    # Not post-quantum: browsers cannot verify ML-DSA yet.
    ssl-default-bind-sigalgs       ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pss_rsae_sha512:rsa_pss_rsae_sha256
```

Frontend (ECDSA P-384 certificate, optional RSA-3072 certificate for clients without ECDSA). `crt`
takes a PEM file with the certificate and the key. To keep the key in a separate
`server-p384.key` file, add `ssl-load-extra-del-ext` to `global`:

```haproxy
frontend https
    bind :443 ssl crt /etc/haproxy/certs/server-p384.pem crt /etc/haproxy/certs/server-rsa3072.pem alpn h2,http/1.1
    default_backend app
```

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client (`-groups X25519MLKEM768:X25519`) | TLS 1.3, `X25519MLKEM768` |
| OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768`, `TLS_AES_256_GCM_SHA384` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Classical TLS 1.3 client (`-groups X25519`) | TLS 1.3, `X25519` (fallback, no PQ protection) |
| Chrome's signature list (ECDSA P-256 first, then RSA-PSS SHA-256, …) | TLS 1.3, `ecdsa_secp384r1_sha384` with the P-384 certificate (HAProxy prefers ECDSA) |
| RSA-only TLS 1.3 client (`-sigalgs rsa_pss_rsae_sha256`) | TLS 1.3, `X25519MLKEM768`, RSA-3072 certificate |
| PKCS#1 v1.5-only or ECDSA P-256-only client | Rejected (handshake failure) |
| TLS 1.2 client | Rejected (protocol version) |

#### Legacy exception: TLS 1.2

Not recommended. These connections get **no post-quantum protection**: TLS 1.2 cannot use ML-KEM.
Use it only for a documented list of clients, on a separate `bind` (port or address), and record it in
the mitigation plan (NSA PP-26-4956, action 2). The bind needs classical groups for TLS 1.2. The other
`global` defaults still apply:

```haproxy
frontend legacy
    # LEGACY EXCEPTION — TLS 1.2 allowed on this bind only, always classical
    bind :8443 ssl crt /etc/haproxy/certs/server-p384.pem ssl-min-ver TLSv1.2 curves X25519MLKEM768:SecP384r1MLKEM1024:X25519:secp384r1 ciphers ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-ECDSA-AES128-GCM-SHA256
    default_backend app
```

Tested with this exception: TLS 1.2 clients negotiated `ECDHE-ECDSA-AES256-GCM-SHA384` over `X25519`,
while ML-KEM clients still got `X25519MLKEM768` over TLS 1.3 on the same bind. CBC suites were rejected.
For RSA certificates add the `ECDHE-RSA-…` variants. Old TLS 1.2 clients that cannot do RSA-PSS also need
`rsa_pkcs1_sha384:rsa_pkcs1_sha256` in `sigalgs`.

### Profile B – Post-quantum for browsers (public websites)

TLS 1.3 with hybrid ML-KEM only. Current browsers connect, and every connection is post-quantum.
Clients without ML-KEM fail the handshake. Use it once your logs show no classical groups under Profile A.

```haproxy
# Profile B: post-quantum for browsers  (global section)
global
    ssl-default-bind-options       ssl-min-ver TLSv1.3 prefer-client-ciphers no-tls-tickets

    # Post-quantum hybrids only: no classical group
    ssl-default-bind-curves        X25519MLKEM768:SecP384r1MLKEM1024

    ssl-default-bind-ciphersuites  TLS_AES_256_GCM_SHA384:TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256

    # SHA-384 signatures only: every current browser offers ECDSA P-384 and RSA-PSS SHA-384
    ssl-default-bind-sigalgs       ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384
```

Frontend: as in Profile A (P-384 plus optional RSA-3072 certificate).

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client, OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Classical client (`-groups X25519` or `secp256r1:secp384r1`) | Rejected (handshake failure) |
| Chrome's signature list | TLS 1.3, `ecdsa_secp384r1_sha384` |
| RSA-PSS SHA-384 client | TLS 1.3, `rsa_pss_rsae_sha384`, RSA-3072 certificate |
| RSA-PSS SHA-256-only client, TLS 1.2 client | Rejected |

### Profile C – Strict CNSA transitional (hybrid)

ML-KEM-1024 key exchange only (hybrid preferred, pure accepted), AES-256, SHA-384 and a P-384
certificate. **Browsers cannot connect.** They only offer `X25519MLKEM768`. Use it for internal
services and APIs whose clients you control.

```haproxy
# Profile C: strict CNSA transitional  (global section)
global
    ssl-default-bind-options       ssl-min-ver TLSv1.3 no-tls-tickets
    ssl-default-bind-curves        SecP384r1MLKEM1024:MLKEM1024
    ssl-default-bind-ciphersuites  TLS_AES_256_GCM_SHA384
    ssl-default-bind-sigalgs       ecdsa_secp384r1_sha384:rsa_pss_rsae_sha384:rsa_pss_pss_sha384

frontend internal
    bind :443 ssl crt /etc/haproxy/certs/server-p384.pem alpn h2,http/1.1
    default_backend app
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` | OK, `SecP384r1MLKEM1024`, `ecdsa_secp384r1_sha384` |
| `-groups MLKEM1024` | OK, `MLKEM1024` |
| Browser-like client (`X25519MLKEM768:X25519`) | Rejected |
| Classical P-384 client, TLS 1.2 client | Rejected |

### Profile D – CNSA 2.0 target (pure PQC)

Pure `MLKEM1024` key exchange **and** an ML-DSA-87 certificate. **Browsers cannot connect**, and
neither can clients that cannot verify ML-DSA. Because of
[HAProxy's certificate selection](#2-profiles), there is no P-384 fallback certificate on this bind.
ML-DSA certificates are not accepted by browsers or public CAs yet, so use a private CA.

```haproxy
# Profile D: CNSA 2.0 target  (global section)
global
    ssl-default-bind-options       ssl-min-ver TLSv1.3 no-tls-tickets
    ssl-default-bind-curves        MLKEM1024
    ssl-default-bind-ciphersuites  TLS_AES_256_GCM_SHA384
    ssl-default-bind-sigalgs       mldsa87

frontend internal
    # ML-DSA-87 certificate only: next to an ECDSA certificate it would never be served
    bind :443 ssl crt /etc/haproxy/certs/server-mldsa87.pem alpn h2,http/1.1
    default_backend app
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups MLKEM1024` | OK, `MLKEM1024`, signature `mldsa87` |
| `-groups MLKEM1024 -sigalgs ecdsa_secp384r1_sha384` (no ML-DSA) | Rejected (no fallback certificate) |
| OpenSSL 3.5 default, `SecP384r1MLKEM1024` | Rejected (handshake failure) |

---

## 3. Certificates

Use the same certificates as for Apache. See [Apache recommendations, step 3](apache.md#3-certificates)
for the ECDSA P-384, RSA-3072 and ML-DSA-87 key and CSR commands (ML-DSA needs OpenSSL ≥ 3.5).
HAProxy expects the certificate, any intermediates and the key in one PEM file:

```bash
cat server-p384.crt intermediate.crt server-p384.key > /etc/haproxy/certs/server-p384.pem
chmod 600 /etc/haproxy/certs/server-p384.pem
```

You can also keep `server-p384.crt` and `server-p384.key` side by side and add
`ssl-load-extra-del-ext` to `global`, as the lab does. HAProxy reads the files before it drops
privileges (`user haproxy` in `global`), so they can stay `root:root` with mode `600`.

---

## 4. Apply

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg && sudo systemctl reload haproxy
```

Docker: `docker exec <container> haproxy -c -f /usr/local/etc/haproxy/haproxy.cfg`, then
`docker kill -s HUP <container>` (master-worker reload).

Like `nginx -t` and unlike Apache's `configtest`, **`haproxy -c` checks the TLS values against OpenSSL**.
An unknown group (on OpenSSL < 3.5, or a typo) or an unknown signature algorithm fails the check, and
the running process keeps its old configuration:

```
Proxy 'web': unable to set SSL curves list to 'X25519MLKEM768:SecP384r1MLKEM1024:X25519MLKEM1024' for bind ':443' at [haproxy.cfg:18].
Proxy 'web': unable to set SSL Signature Algorithm list to '…:mldsa99' for bind ':443' at [haproxy.cfg:18].
[ALERT]    (1) : Fatal errors found in configuration.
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

If you don't have OpenSSL 3.5 locally, the `haproxy:3.2` image includes it:

```bash
docker run --rm --entrypoint sh haproxy:3.2 -c 'echo | openssl s_client -connect example.com:443 -brief 2>&1 | grep -E "Protocol|group"'
```

**Server side:** HAProxy knows the negotiated group (`ssl_fc_curve`) and the certificate it served
(`ssl_f_key_alg`, `ssl_f_sig_alg`). Log the group to see how many clients use post-quantum key
exchange, and whether Profile A's classical fallback is still needed:

```haproxy
defaults
    log-format "%ci:%cp [%tr] %ft %b/%s %ST %B %sslv %[ssl_fc_cipher] %[ssl_fc_curve]"
```

Tested log lines:

```
172.26.0.3:59242 [04/Dec/2026:11:35:27.043] web~ web/<NOSRV> 200 73 TLSv1.3 TLS_AES_256_GCM_SHA384 X25519MLKEM768
```

Rejected handshakes are logged as well, with OpenSSL's reason:

```
172.26.0.3:59228 [04/Dec/2026:11:35:27.038] web/1: SSL handshake failure (error:0A000102:SSL routines::unsupported protocol)
```

```bash
# Share of key exchange groups in the log
awk '{print $NF}' /var/log/haproxy.log | sort | uniq -c | sort -rn
```

To forward the group to the application, use
`http-request set-header X-TLS-Group %[ssl_fc_curve]`. In a browser: Chrome/Edge DevTools →
**Privacy and security** (or **Security**) shows `X25519MLKEM768`; Firefox: padlock →
**Connection secure** → **More information**.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `haproxy -c`: `unable to set SSL curves list` | OpenSSL < 3.5 (or a typo): unknown group name | Check `haproxy -vv` and `openssl list -tls-groups`, see [step 1](#1-check-prerequisites) |
| `unable to set SSL Signature Algorithm list` | Unknown name, for example `mldsa87` on OpenSSL < 3.5 | As above |
| Group in the log is `X25519` | Client has no ML-KEM (Profile A fallback), or a `bind` sets its own `curves` | `grep -n "curves" /etc/haproxy/haproxy.cfg`; test with `-groups X25519MLKEM768` |
| ML-DSA certificate never served | HAProxy prefers the ECDSA certificate for the same name | ML-DSA certificate alone on its own `bind`, see [Profile D](#profile-d--cnsa-20-target-pure-pqc) |
| Browsers fail on Profile C or D | Expected: browsers only offer `X25519MLKEM768` | Use Profile A or B for anything browsers reach |
| `SSL handshake failure` in the log, `alert 40` at the client | No common group, cipher or signature algorithm | Compare client `-groups` / `-sigalgs` with the profile |
| Larger handshakes / middlebox drops | ML-KEM key shares (and ML-DSA certs) are bigger and may span several packets | Update or bypass broken middleboxes; Profile A lets affected clients fall back to classical |

---

## References

- [NSA PP-26-4956: Immediate Actions to Push Toward Post-Quantum](../2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf), action 2 (TLS 1.3) and Appendix (CNSA algorithms)
- [HAProxy 3.2 configuration manual](https://docs.haproxy.org/3.2/configuration.html): `bind` options `curves`, `sigalgs`, `ciphersuites`, `ssl-min-ver`; `ssl-default-bind-*`; `ssl-load-extra-del-ext`; sample fetch `ssl_fc_curve`
- [OpenSSL 3.5 `SSL_CONF_cmd` (Groups, Ciphersuites, SignatureAlgorithms)](https://docs.openssl.org/3.5/man3/SSL_CONF_cmd/)
- [IETF draft: CNSA 2.0 profile for TLS 1.3](https://datatracker.ietf.org/doc/draft-becker-cnsa2-tls-profile/)
