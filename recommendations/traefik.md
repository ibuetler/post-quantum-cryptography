# Traefik PQC Recommendations

Copy/paste configurations to enable post-quantum key exchange (ML-KEM) for TLS termination in Traefik.

> **Tested with:** Traefik 3.8.0, built with Go 1.27.4 (official `traefik:v3` Docker image), 2026-12-04.
> Every profile below was loaded and verified with `openssl s_client` handshakes.
>
> **Try it locally:** `docker compose up -d --build` in the repo root starts all four profiles
> (ports 9473–9476) with a self-signed lab PKI; `docker compose run --rm test traefik` runs the
> handshake test matrix. Lab config: [`docker/traefik/`](../docker/traefik/).
> Live: [post-quantum-crypto.hacking-lab.com:9473](https://post-quantum-crypto.hacking-lab.com:9473/).
> See [Local PQC lab](../README.md#local-pqc-lab).

Traefik doesn't use OpenSSL. It uses Go's `crypto/tls`, so what you can configure depends on the Go
version Traefik was built with, and on the names Traefik's own configuration accepts.

| Profile | Use for | Key exchange | Clients |
|---------|---------|--------------|---------|
| [A – Compatible](#profile-a--compatible-public-websites) | Public websites, all TLS 1.3 clients | Hybrid ML-KEM first, classical fallback | All TLS 1.3 clients; ML-KEM clients get PQ |
| [B – Post-quantum for browsers](#profile-b--post-quantum-for-browsers-public-websites) | Public websites, modern clients | Hybrid `X25519MLKEM768` / `SecP384r1MLKEM1024` only | Current browsers; clients without ML-KEM fail |
| [C – Strict, hybrid](#profile-c--strict-cnsa-transitional-hybrid) | Internal / high-assurance, CNSA 2.0 transition | `SecP384r1MLKEM1024` only (**no pure `MLKEM1024`**) | OpenSSL ≥ 3.5 clients configured for it; **browsers fail** |
| [D – CNSA 2.0 target](#profile-d--cnsa-20-target-ml-dsa-hybrid-ml-kem) | Internal, ML-DSA certificate | `SecP384r1MLKEM1024` only (**no pure `MLKEM1024`**) | OpenSSL ≥ 3.5 clients with ML-DSA; **browsers fail**, no fallback certificate |

## What Traefik can and cannot do (tested)

| Setting | Apache / NGINX / HAProxy | Traefik (`tls.options.<name>`) |
|---------|--------------------------|--------------------------------|
| Protocols | TLS 1.3 only | `minVersion: VersionTLS13` |
| Key exchange groups | any OpenSSL 3.5 group | `curvePreferences`: `X25519MLKEM768`, `SecP384r1MLKEM1024`, `X25519`, `CurveP256`, `CurveP384`, `CurveP521`. **Pure `MLKEM1024` is rejected** (`invalid CurveID`) |
| TLS 1.3 cipher suites | configurable | **not configurable**: Go picks AES-128-GCM first, then AES-256-GCM and ChaCha20-Poly1305 |
| TLS 1.2 cipher suites | configurable | `cipherSuites` (Go ignores the order you list them in) |
| Signature algorithms | configurable | **not configurable**: Go picks one that fits the certificate |
| Certificates | several per site, chosen by the client's signature algorithms | **one per host name**: Traefik keeps the first and skips the rest (only a `DEBUG` log line) |
| ML-DSA certificate | PEM key from OpenSSL | works, but the key must be **seed-only** (see [Certificates](#3-certificates)) |
| Session tickets off | `SSLSessionTickets off` etc. | `disableSessionTickets: true` |
| Negotiated group (logging) | NGINX, HAProxy | not available |

> **Two Traefik pitfalls (both verified):**
>
> 1. **TLS options are chosen by host name (SNI).** A router uses its `tls.options` only if its
>    rule contains `Host(…)`. A router without a host name, a client without SNI, and a name no router
>    matches all get the options named **`default`**. Traefik only logs this as an error. So put
>    your profile in `tls.options.default` and add `sniStrict: true`. Clients without SNI or with
>    an unknown name are then rejected.
> 2. **Traefik does not check option values in advance.** An invalid group name (for example
>    `MLKEM1024`) is only an `ERR` line in the log: `building TLS config: invalid CurveID in curvePreferences`.
>    Routers using those options are dropped, so their host name stops answering. Traefik has no
>    command to test a configuration, so check the log after every change.

---

## 1. Check prerequisites

You need Traefik **v3 built with Go ≥ 1.27** for `SecP384r1MLKEM1024` and ML-DSA certificates. Go 1.24 and
later already include `X25519MLKEM768` (Profiles A and B).

```bash
traefik version            # look for "Go version: go1.27" or later
docker run --rm traefik:v3 version
```

TLS options are **dynamic configuration**: put them in a file for the
[file provider](https://doc.traefik.io/traefik/providers/file/), not in `traefik.yml`. Routers defined
with Docker or Kubernetes labels can use them as `<name>@file`.

---

## 2. Profiles

Put **one** profile in `tls.options.default`. Every router that doesn't name other options uses it,
and so does every client that sends no SNI or an unknown name.

### Profile A – Compatible (public websites)

TLS 1.3 only. Hybrid ML-KEM for every client that supports it (current Chrome, Edge, Firefox, Safari,
curl/OpenSSL ≥ 3.5), classical ECDHE for TLS 1.3 clients without ML-KEM. This is the safe first step
for public sites. Traefik can't log the negotiated group, so check it from the client side
(see [Verify](#5-verify)) before you move on to
[Profile B](#profile-b--post-quantum-for-browsers-public-websites).

```yaml
# /etc/traefik/dynamic/pqc-tls.yml  — Profile A: compatible  (file provider)
# Requires Traefik v3 built with Go >= 1.27
tls:
  options:
    default:
      # TLS 1.3 only: ML-KEM key exchange exists only in TLS 1.3
      minVersion: VersionTLS13
      # Hybrid ML-KEM first, classical fallback for clients without ML-KEM (no PQ protection)
      curvePreferences: [X25519MLKEM768, SecP384r1MLKEM1024, X25519, CurveP384, CurveP256]
      # Reject clients without SNI or with an unknown name instead of guessing
      sniStrict: true
      disableSessionTickets: true

  certificates:
    - certFile: /etc/traefik/certs/example.com-p384.crt
      keyFile: /etc/traefik/certs/example.com-p384.key
```

Use an ECDSA P-384 certificate. Traefik serves only one certificate per name, so there is no RSA
certificate as a fallback. ACME (Let's Encrypt) certificates work as well: request ECDSA with
`keyType: EC384` in the certificate resolver.

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client (`-groups X25519MLKEM768:X25519`) | TLS 1.3, `X25519MLKEM768` |
| OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768`, `TLS_AES_128_GCM_SHA256` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Classical TLS 1.3 client (`-groups X25519`) | TLS 1.3, `X25519` (fallback, no PQ protection) |
| Chrome's signature list | TLS 1.3, `ecdsa_secp384r1_sha384` |
| RSA-only client, PKCS#1 v1.5-only or ECDSA P-256-only client | Rejected |
| TLS 1.2 client, client without SNI | Rejected |

#### Legacy exception: TLS 1.2

Not recommended. These connections get **no post-quantum protection**: TLS 1.2 cannot use ML-KEM.
Give the legacy clients their own entry point and options, and record the exception in the mitigation
plan (NSA PP-26-4956, action 2):

```yaml
tls:
  options:
    legacy-tls12:            # LEGACY EXCEPTION — always classical on TLS 1.2
      minVersion: VersionTLS12
      curvePreferences: [X25519MLKEM768, SecP384r1MLKEM1024, X25519, CurveP384]
      cipherSuites:
        - TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384
        - TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256
        - TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256
      disableSessionTickets: true

http:
  routers:
    legacy:
      entryPoints: [legacy]          # e.g. :8443
      rule: "Host(`example.com`)"
      service: app
      tls:
        options: legacy-tls12
```

Tested with this exception: TLS 1.2 clients negotiated `ECDHE-ECDSA-AES128-GCM-SHA256` over `X25519`
(Go's choice, not the first suite in the list), CBC suites were rejected, and ML-KEM clients still got
`X25519MLKEM768` over TLS 1.3 on the same entry point.

### Profile B – Post-quantum for browsers (public websites)

TLS 1.3 with hybrid ML-KEM only. Current browsers connect, and every connection is post-quantum.
Clients without ML-KEM fail the handshake.

```yaml
# Profile B: post-quantum for browsers
tls:
  options:
    default:
      minVersion: VersionTLS13
      # Post-quantum hybrids only: no classical group
      curvePreferences: [X25519MLKEM768, SecP384r1MLKEM1024]
      sniStrict: true
      disableSessionTickets: true
```

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client, OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768` |
| CNSA hybrid client (`-groups SecP384r1MLKEM1024`) | TLS 1.3, `SecP384r1MLKEM1024` |
| Classical client (`-groups X25519` or `secp256r1:secp384r1`) | Rejected (handshake failure) |
| Chrome's signature list | TLS 1.3, `ecdsa_secp384r1_sha384` |
| RSA-only client, TLS 1.2 client | Rejected |

### Profile C – Strict CNSA transitional (hybrid)

ML-KEM-1024 key exchange as the hybrid `SecP384r1MLKEM1024`, with a P-384 certificate. Go has no pure
`MLKEM1024`, so clients that offer *only* the pure group fail. **Browsers cannot connect:** they only
offer `X25519MLKEM768`. Use it for internal services and APIs whose clients you control.

The CNSA 2.0 strength of AES-256 cannot be enforced: Go negotiates `TLS_AES_128_GCM_SHA256`
whenever the client offers it. If you need AES-256 only, put HAProxy, NGINX or Apache in front of it.

```yaml
# Profile C: strict CNSA transitional
tls:
  options:
    default:
      minVersion: VersionTLS13
      curvePreferences: [SecP384r1MLKEM1024]
      sniStrict: true
      disableSessionTickets: true
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` | OK, `SecP384r1MLKEM1024`, `ecdsa_secp384r1_sha384` |
| `-groups MLKEM1024` (pure) | Rejected (Go has no pure ML-KEM-1024) |
| Browser-like client (`X25519MLKEM768:X25519`) | Rejected |
| Classical P-384 client, TLS 1.2 client | Rejected |

### Profile D – CNSA 2.0 target (ML-DSA, hybrid ML-KEM)

An ML-DSA-87 certificate, so authentication is post-quantum, with the hybrid `SecP384r1MLKEM1024`
key exchange. The CNSA 2.0 end state, pure `MLKEM1024`, is not possible with Go yet.
**Browsers cannot connect.** Because Traefik keeps one certificate per host name, the ML-DSA
certificate must be the **only** certificate for that name, with no classical fallback. The lab runs
Profile D in a second Traefik instance for exactly that reason. ML-DSA certificates are not accepted by
browsers or public CAs yet, so use a private CA.

```yaml
# Profile D: CNSA 2.0 target (as far as Go allows)
tls:
  options:
    default:
      minVersion: VersionTLS13
      curvePreferences: [SecP384r1MLKEM1024]
      sniStrict: true
      disableSessionTickets: true

  certificates:
    # The only certificate for this host name; key in seed-only form (see Certificates)
    - certFile: /etc/traefik/certs/internal-mldsa87.crt
      keyFile: /etc/traefik/certs/internal-mldsa87-seed.key
```

Tested result:

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` | OK, `SecP384r1MLKEM1024`, signature `mldsa87` |
| `-groups SecP384r1MLKEM1024 -sigalgs ecdsa_secp384r1_sha384` (no ML-DSA) | Rejected (no fallback certificate) |
| `-groups MLKEM1024` (pure) | Rejected (Go has no pure ML-KEM-1024) |
| Browser-like client, OpenSSL 3.5 default | Rejected |

---

## 3. Certificates

Use the same certificates as for Apache. See [Apache recommendations, step 3](apache.md#3-certificates)
for the ECDSA P-384 and ML-DSA-87 key and CSR commands (ML-DSA needs OpenSSL ≥ 3.5).

**ML-DSA keys:** Go only reads ML-DSA private keys that hold just the seed. By default OpenSSL 3.5 writes
the seed and the expanded key together, and Traefik refuses that key with
`x509: ML-DSA private keys with both seed and expanded key are not supported`. Convert it:

```bash
openssl pkey -in server-mldsa87.key -provparam ml-dsa.output_formats=seed-only -out server-mldsa87-seed.key
```

The converted key is the same key. The certificate stays valid, and OpenSSL-based servers read it too.

**One certificate per host name:** when several certificates cover the same name, Traefik keeps the
first and skips the rest. That shows only in the `DEBUG` log, as `Skipping addition of certificate for domain(s)`.
ECDSA plus RSA, or ECDSA plus ML-DSA, for the same name isn't possible, unlike Apache and NGINX.

---

## 4. Apply

The file provider picks up changes on its own when `watch: true` is set (the default for
`providers.file.directory`), and Traefik also reads them when it starts. Afterwards, check the log for errors:

```bash
docker logs traefik 2>&1 | grep -E "ERR|invalid CurveID|cannot be applied"
```

| Log line | Meaning |
|----------|---------|
| `invalid CurveID in curvePreferences: MLKEM1024` | Unknown or unsupported group (here: pure ML-KEM-1024). Routers using these options are dropped |
| `… with no domains in its rule, is configured with a TLS options different than the default one, default TLSOptions will be applied` | The router has no `Host()` rule, so it gets the `default` options |
| `failed to parse private key: x509: ML-DSA private keys with both seed and expanded key are not supported` | Convert the key to seed-only, see [Certificates](#3-certificates) |

---

## 5. Verify

Traefik doesn't log or forward the negotiated group, so check it from the client side, with OpenSSL ≥ 3.5:

```bash
HOST=example.com

# Profiles A and B: expect "Negotiated TLS1.3 group: X25519MLKEM768"
echo | openssl s_client -connect $HOST:443 -servername $HOST -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Profiles C and D: expect "Negotiated TLS1.3 group: SecP384r1MLKEM1024" (D also "Signature type: mldsa87")
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups SecP384r1MLKEM1024 -brief 2>&1 | grep -E "Protocol|Signature type|group"

# Profiles B, C, D must reject classical key exchange: expect "handshake failure"
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups X25519 2>&1 | grep -E "alert|group"

# sniStrict: a client without SNI must be rejected
echo | openssl s_client -connect $HOST:443 -noservername 2>&1 | grep -E "alert|Cipher is"
```

In a browser: Chrome/Edge DevTools → **Privacy and security** (or **Security**) shows `X25519MLKEM768`;
Firefox: padlock → **Connection secure** → **More information**.

---

## 6. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| Classical or TLS 1.2 clients connect although the options forbid it | Router without `Host()` rule, client without SNI, or unknown name: the `default` options apply | Put the profile in `tls.options.default` and set `sniStrict: true` |
| A host stops answering after a change | Invalid option value (for example `MLKEM1024`): the router is dropped | `grep ERR` in the log, see [Apply](#4-apply) |
| ML-DSA certificate never served | Another certificate covers the same name and was loaded first | One certificate per name, see [Certificates](#3-certificates) |
| `failed to parse private key … seed and expanded key` | ML-DSA key in OpenSSL's default format | Convert to seed-only |
| Clients offering only `MLKEM1024` fail | Go has no pure ML-KEM-1024 | Use `SecP384r1MLKEM1024`; for pure ML-KEM, terminate TLS in HAProxy, NGINX or Apache |
| Cipher is AES-128 although AES-256 is listed | Go ignores the order and has no TLS 1.3 suite setting | Expected; see [Profile C](#profile-c--strict-cnsa-transitional-hybrid) |
| Browsers fail on Profile C or D | Expected: browsers only offer `X25519MLKEM768` | Use Profile A or B for anything browsers reach |

---

## References

- [NSA PP-26-4956: Immediate Actions to Push Toward Post-Quantum](../2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf), action 2 (TLS 1.3) and Appendix (CNSA algorithms)
- [Traefik TLS options](https://doc.traefik.io/traefik/https/tls/#tls-options): `minVersion`, `curvePreferences`, `cipherSuites`, `sniStrict`, `disableSessionTickets`
- [Go `crypto/tls`](https://pkg.go.dev/crypto/tls): `CurveID` (`X25519MLKEM768`, `SecP384r1MLKEM1024`), TLS 1.3 cipher suites not configurable
- [IETF draft: CNSA 2.0 profile for TLS 1.3](https://datatracker.ietf.org/doc/draft-becker-cnsa2-tls-profile/)
