# Caddy PQC Recommendations

Copy/paste configurations to enable post-quantum key exchange (ML-KEM) in Caddy, **as far as Caddy allows**.
Where Caddy cannot follow a profile, this document says so and gives the closest configuration.

> **Tested with:** Caddy 2.11.9, built with Go 1.27.3 (official `caddy:2` Docker image), 2026-12-04.
> Every profile below was loaded and verified with `openssl s_client` handshakes.
>
> **Try it locally:** `docker compose up -d --build` in the repo root starts all four profiles
> (ports 9483–9486) with a self-signed lab PKI; `docker compose run --rm test caddy` runs the
> handshake test matrix. Lab config: [`docker/caddy/Caddyfile`](../docker/caddy/Caddyfile).
> Live: [post-quantum-crypto.hacking-lab.com:9483](https://post-quantum-crypto.hacking-lab.com:9483/).
> See [Local PQC lab](../README.md#local-pqc-lab).

Caddy uses Go's `crypto/tls`. Hybrid ML-KEM-768 (`X25519MLKEM768`, what browsers send) works and is on by
default. **ML-KEM-1024 is not possible**, neither the hybrid nor the pure group: Caddy's `curves` option
accepts `x25519mlkem768` as its only post-quantum name, although Go 1.27 itself supports
`SecP384r1MLKEM1024` and `MLKEM1024` (Traefik, also Go, offers the hybrid). Profiles C and D therefore
cannot be met. For ML-KEM-1024, terminate TLS in front of Caddy with HAProxy, NGINX or Apache.

| Profile | Use for | Key exchange in Caddy | Status |
|---------|---------|----------------------|--------|
| [A – Compatible](#profile-a--compatible-public-websites) | Public websites, all TLS 1.3 clients | `x25519mlkem768` first, classical fallback | **Possible**, without the CNSA hybrid |
| [B – Post-quantum for browsers](#profile-b--post-quantum-for-browsers-public-websites) | Public websites, modern clients | `x25519mlkem768` only | **Possible**, without the CNSA hybrid and SHA-384-only signatures |
| [C – Strict, hybrid](#profile-c--strict-cnsa-transitional-not-possible) | Internal, CNSA 2.0 transition | needs ML-KEM-1024 | **Not possible**; closest: `x25519mlkem768` only, P-384 certificate |
| [D – CNSA 2.0 target](#profile-d--cnsa-20-target-partly-possible) | Internal, ML-DSA certificate | needs pure ML-KEM-1024 | **Partly**: ML-DSA-87 certificate works, key exchange stays `x25519mlkem768` |

## What Caddy can and cannot do (tested)

| Setting | Caddyfile (`tls { … }` in a site) | Status |
|---------|-----------------------------------|--------|
| Protocols | `protocols tls1.3` | possible |
| Key exchange groups | `curves x25519mlkem768 x25519 secp256r1 secp384r1 secp521r1` | **no ML-KEM-1024**: `curves secp384r1mlkem1024` fails with `Wrong curve name or curve not supported` |
| TLS 1.3 cipher suites | – | **not possible** (Go): AES-128-GCM first, then AES-256-GCM and ChaCha20-Poly1305 |
| TLS 1.2 cipher suites | `ciphers …` | possible (Go ignores the order) |
| Signature algorithms | – | **not possible** (Go picks one that fits the certificate) |
| Several certificates | `tls cert key` more than once in a site | possible: Caddy serves the one the client can verify (RSA fallback works) |
| ML-DSA certificate | `tls mldsa.crt mldsa-seed.key` | possible, key must be **seed-only**; next to an ECDSA certificate Caddy prefers ECDSA |
| Session tickets off | – (Caddyfile) | **only in JSON**: `"session_tickets": {"disabled": true}` in the `tls` app |
| Negotiated group | template `{{.Req.TLS.CurveID}}` | possible: the lab's status page shows it |

---

## 1. Check prerequisites

```bash
caddy version
caddy build-info | grep "^go"     # Go 1.24+ has x25519mlkem768; ML-DSA certificates tested with Go 1.27
```

Caddy negotiates `X25519MLKEM768` **by default** (tested with 2.11). If you don't set `curves`, browsers
already get hybrid post-quantum key exchange, with `X25519` as classical fallback. Set `protocols tls1.3`
and `curves` to go further.

The Caddyfile has no global setting for protocols or groups. Put the settings in a snippet and
`import` it in every site (tested):

```caddyfile
(pqc-tls) {
	tls {
		protocols tls1.3
		curves x25519mlkem768
	}
}

example.com {
	import pqc-tls
	reverse_proxy app:8080
}
```

`tls { … }` without a certificate keeps Caddy's automatic HTTPS (ACME). To get ECDSA P-384
certificates from ACME, set `key_type p384` in the global options (not tested in the lab, which
uses its own PKI).

---

## 2. Profiles

### Profile A – Compatible (public websites)

TLS 1.3 only, hybrid ML-KEM-768 for every client that supports it, classical ECDHE for the rest.
**Not possible:** also accepting the CNSA hybrid `SecP384r1MLKEM1024`. Clients that offer only that
group fail. No browser does that.

```caddyfile
example.com {
	tls /etc/caddy/certs/server-p384.crt /etc/caddy/certs/server-p384.key {
		protocols tls1.3
		curves x25519mlkem768 x25519 secp384r1 secp256r1
	}
	# Optional second certificate for clients without ECDSA; Caddy serves the one the client can verify
	tls /etc/caddy/certs/server-rsa3072.crt /etc/caddy/certs/server-rsa3072.key
	reverse_proxy app:8080
}
```

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client (`-groups X25519MLKEM768:X25519`), OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768` |
| CNSA hybrid-only client (`-groups SecP384r1MLKEM1024`) | Rejected (not possible in Caddy) |
| Classical TLS 1.3 client (`-groups X25519`) | TLS 1.3, `X25519` (fallback, no PQ protection) |
| Chrome's signature list | TLS 1.3, `ecdsa_secp384r1_sha384` |
| RSA-only client (`-sigalgs rsa_pss_rsae_sha256`) | TLS 1.3, RSA-3072 certificate |
| PKCS#1 v1.5-only or ECDSA P-256-only client | Rejected |
| TLS 1.2 client | Rejected |

#### Legacy exception: TLS 1.2

Not recommended. These connections get **no post-quantum protection**: TLS 1.2 cannot use ML-KEM.
Use a separate site address (port) and record the exception in the mitigation plan (NSA PP-26-4956, action 2):

```caddyfile
example.com:8443 {
	# LEGACY EXCEPTION — TLS 1.2 allowed, always classical
	tls /etc/caddy/certs/server-p384.crt /etc/caddy/certs/server-p384.key {
		protocols tls1.2 tls1.3
		curves x25519mlkem768 x25519 secp384r1
		ciphers TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256 TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256
	}
	reverse_proxy app:8080
}
```

Tested: TLS 1.2 clients negotiated `ECDHE-ECDSA-AES128-GCM-SHA256` over `X25519` (Go's choice, not the
first in the list), CBC suites were rejected, and ML-KEM clients still got `X25519MLKEM768` over TLS 1.3.

### Profile B – Post-quantum for browsers (public websites)

TLS 1.3 with hybrid ML-KEM only: current browsers connect, and every connection is post-quantum.
**Not possible:**
- also accepting `SecP384r1MLKEM1024`;
- limiting handshake signatures to SHA-384. RSA clients that only offer `rsa_pss_rsae_sha256` still connect.

```caddyfile
example.com {
	tls /etc/caddy/certs/server-p384.crt /etc/caddy/certs/server-p384.key {
		protocols tls1.3
		curves x25519mlkem768
	}
	tls /etc/caddy/certs/server-rsa3072.crt /etc/caddy/certs/server-rsa3072.key
	reverse_proxy app:8080
}
```

Tested result:

| Client | Result |
|--------|--------|
| Browser-like client, OpenSSL 3.5 default | TLS 1.3, `X25519MLKEM768` |
| Classical client (`-groups X25519` or `secp256r1:secp384r1`) | Rejected (handshake failure) |
| CNSA hybrid-only client | Rejected (not possible in Caddy) |
| Chrome's signature list | TLS 1.3, `ecdsa_secp384r1_sha384` |
| RSA-PSS SHA-384 client | TLS 1.3, `rsa_pss_rsae_sha384`, RSA-3072 certificate |
| RSA-PSS SHA-256-only client | **Accepted** (other labs reject it: signature algorithms not configurable) |
| TLS 1.2 client | Rejected |

### Profile C – Strict CNSA transitional (not possible)

The profile requires ML-KEM-1024 key exchange (`SecP384r1MLKEM1024`, `MLKEM1024`) and AES-256. **Caddy can
do neither.** The closest configuration still requires post-quantum key exchange, but ML-KEM-768. It is
the same as Profile B with only the P-384 certificate, and **browsers can connect**:

```caddyfile
internal.example.com {
	# NOT POSSIBLE: ML-KEM-1024 only. Closest: hybrid ML-KEM-768 only.
	tls /etc/caddy/certs/server-p384.crt /etc/caddy/certs/server-p384.key {
		protocols tls1.3
		curves x25519mlkem768
	}
	reverse_proxy app:8080
}
```

Tested result (lab port 9485):

| Client | Result |
|--------|--------|
| `-groups SecP384r1MLKEM1024` or `-groups MLKEM1024` | Rejected (not possible in Caddy) |
| Browser-like client (`X25519MLKEM768`) | TLS 1.3, `X25519MLKEM768` (the other labs reject it here) |
| Classical P-384 client, TLS 1.2 client | Rejected |

If you need Profile C, put HAProxy, NGINX or Apache in front of Caddy for TLS.

### Profile D – CNSA 2.0 target (partly possible)

**Possible:** an ML-DSA-87 certificate, so authentication is post-quantum.
**Not possible:** pure `MLKEM1024` key exchange, which stays hybrid ML-KEM-768.
**Browsers cannot connect:** they cannot verify ML-DSA.

Next to a P-384 certificate, Caddy serves ECDSA to every client that accepts it. The ML-DSA
certificate then reaches only clients that offer nothing else. So the lab configures ML-DSA only,
with no classical fallback:

```caddyfile
internal.example.com {
	# NOT POSSIBLE: pure ML-KEM-1024. Possible: ML-DSA-87 certificate (key in seed-only form).
	tls /etc/caddy/certs/server-mldsa87.crt /etc/caddy/certs/server-mldsa87-seed.key {
		protocols tls1.3
		curves x25519mlkem768
	}
	reverse_proxy app:8080
}
```

Tested result (lab port 9486):

| Client | Result |
|--------|--------|
| OpenSSL 3.5 default, `-groups X25519MLKEM768` | TLS 1.3, `X25519MLKEM768`, signature `mldsa87` |
| ECDSA-only client (`-sigalgs ecdsa_secp384r1_sha384`) | Rejected (no fallback certificate) |
| `-groups MLKEM1024` | Rejected (not possible in Caddy) |
| Classical X25519 client | Rejected |

---

## 3. Certificates

Use the same certificates as for Apache. See [Apache recommendations, step 3](apache.md#3-certificates)
for the ECDSA P-384, RSA-3072 and ML-DSA-87 key and CSR commands (ML-DSA needs OpenSSL ≥ 3.5).

**ML-DSA keys:** Go only reads ML-DSA private keys that hold just the seed. OpenSSL 3.5 writes
the seed and the expanded key by default. Convert the key (it stays the same key, and the certificate stays valid):

```bash
openssl pkey -in server-mldsa87.key -provparam ml-dsa.output_formats=seed-only -out server-mldsa87-seed.key
```

---

## 4. Session tickets (JSON only)

The other labs turn session tickets off: if the ticket key leaks, recorded resumed sessions can be
decrypted. The Caddyfile has no option for it. Caddy's JSON config does. Adapt the Caddyfile and
add one key to the `tls` app:

```bash
caddy adapt --config /etc/caddy/Caddyfile > /etc/caddy/caddy.json
```

```json
{
  "apps": {
    "tls": {
      "session_tickets": { "disabled": true },
      "certificates": { "...": "..." }
    }
  }
}
```

```bash
caddy run --config /etc/caddy/caddy.json
```

Tested: with the key, no session tickets are sent; without it, the client gets session tickets. The lab does this at container start, see
[`docker/caddy/pqc-entrypoint.sh`](../docker/caddy/pqc-entrypoint.sh).

---

## 5. Apply

```bash
caddy validate --config /etc/caddy/Caddyfile && caddy reload --config /etc/caddy/Caddyfile
```

`caddy validate` rejects unknown group names (for example `secp384r1mlkem1024`):
`Wrong curve name or curve not supported`. The running config stays as it was.

---

## 6. Verify

With OpenSSL ≥ 3.5:

```bash
HOST=example.com

# Profiles A and B: expect "Negotiated TLS1.3 group: X25519MLKEM768"
echo | openssl s_client -connect $HOST:443 -servername $HOST -brief 2>&1 | grep -E "Protocol|Ciphersuite|group"

# Profile B: classical key exchange must be rejected ("handshake failure")
echo | openssl s_client -connect $HOST:443 -servername $HOST -groups X25519 2>&1 | grep -E "alert|group"

# Profile D: expect "Signature type: mldsa87"
echo | openssl s_client -connect $HOST:443 -servername $HOST -brief 2>&1 | grep -E "Signature type|group"
```

**Server side:** Caddy templates can read the negotiated group (`{{.Req.TLS.CurveID}}`, see the lab's
[status page](../docker/caddy/htdocs/index.html)).

---

## 7. Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Wrong curve name or curve not supported: 'secp384r1mlkem1024'` | Caddy accepts only `x25519mlkem768` as post-quantum group | Not possible in Caddy; use HAProxy, NGINX or Apache for ML-KEM-1024 |
| `failed to parse private key … seed and expanded key` | ML-DSA key in OpenSSL's default format | Convert to seed-only, see [Certificates](#3-certificates) |
| ML-DSA certificate not served | An ECDSA certificate for the same site: Caddy prefers it | Configure the ML-DSA certificate alone |
| Session tickets still sent | Caddyfile has no option | JSON `session_tickets.disabled`, see [step 4](#4-session-tickets-json-only) |
| RSA clients with SHA-256 signatures connect on Profile B | Signature algorithms are not configurable in Go | Expected; serve only the ECDSA certificate to avoid RSA entirely |
| Cipher is AES-128 | Go has no TLS 1.3 cipher suite setting | Expected |
| Clients without SNI rejected | Sites with host names only match by SNI | Expected; a site address without a host (`https://:443`) also accepts them |

---

## References

- [NSA PP-26-4956: Immediate Actions to Push Toward Post-Quantum](../2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf), action 2 (TLS 1.3) and Appendix (CNSA algorithms)
- [Caddyfile `tls` directive](https://caddyserver.com/docs/caddyfile/directives/tls): `protocols`, `curves`, `ciphers`
- [Caddy JSON: `apps.tls.session_tickets`](https://caddyserver.com/docs/json/apps/tls/session_tickets/)
- [Go `crypto/tls`](https://pkg.go.dev/crypto/tls): `CurveID`, TLS 1.3 cipher suites not configurable
- [IETF draft: CNSA 2.0 profile for TLS 1.3](https://datatracker.ietf.org/doc/draft-becker-cnsa2-tls-profile/)
