# Post-Quantum Cryptography (PQC)

A working collection of sources, notes and **practical configuration recommendations**
for moving TLS-terminating software to post-quantum cryptography: web servers,
reverse proxies and load balancers such as Apache httpd, NGINX, Traefik, HAProxy and Caddy.

The goal is to turn advisories and standards (NSA, CISA, NIST, BSI, NCSC, IETF …) into
concrete, tested settings that an operator can apply and verify.

## Live test site

**[post-quantum-crypto.hacking-lab.com](https://post-quantum-crypto.hacking-lab.com)** runs the lab from this repository on the
internet. The landing page explains the background and links to every test environment;
each environment runs the same four hardening profiles:

| Profile | Apache httpd | NGINX | HAProxy | Traefik | Caddy | Browsers |
|---------|--------------|-------|---------|---------|-------|----------|
| A – Compatible (hybrid ML-KEM first, classical fallback) | [:9443](https://post-quantum-crypto.hacking-lab.com:9443/) | [:9453](https://post-quantum-crypto.hacking-lab.com:9453/) | [:9463](https://post-quantum-crypto.hacking-lab.com:9463/) | [:9473](https://post-quantum-crypto.hacking-lab.com:9473/) | [:9483](https://post-quantum-crypto.hacking-lab.com:9483/) | yes |
| B – Post-quantum for browsers (hybrid ML-KEM only) | [:9444](https://post-quantum-crypto.hacking-lab.com:9444/) | [:9454](https://post-quantum-crypto.hacking-lab.com:9454/) | [:9464](https://post-quantum-crypto.hacking-lab.com:9464/) | [:9474](https://post-quantum-crypto.hacking-lab.com:9474/) | [:9484](https://post-quantum-crypto.hacking-lab.com:9484/) | yes |
| C – Strict hybrid (ML-KEM-1024 only) | [:9445](https://post-quantum-crypto.hacking-lab.com:9445/) | [:9455](https://post-quantum-crypto.hacking-lab.com:9455/) | [:9465](https://post-quantum-crypto.hacking-lab.com:9465/) | [:9475](https://post-quantum-crypto.hacking-lab.com:9475/) | [:9485](https://post-quantum-crypto.hacking-lab.com:9485/) | no, needs OpenSSL ≥ 3.5 |
| D – CNSA 2.0 target (ML-KEM-1024 + ML-DSA-87) | [:9446](https://post-quantum-crypto.hacking-lab.com:9446/) | [:9456](https://post-quantum-crypto.hacking-lab.com:9456/) | [:9466](https://post-quantum-crypto.hacking-lab.com:9466/) | [:9476](https://post-quantum-crypto.hacking-lab.com:9476/) | [:9486](https://post-quantum-crypto.hacking-lab.com:9486/) | no, needs OpenSSL ≥ 3.5 |

Compare profiles: [Apache](https://post-quantum-crypto.hacking-lab.com:9443/compare.shtml) · [NGINX](https://post-quantum-crypto.hacking-lab.com:9453/compare.shtml) · [HAProxy](https://post-quantum-crypto.hacking-lab.com:9463/compare.shtml) · [Traefik](https://post-quantum-crypto.hacking-lab.com:9473/compare.shtml) · [Caddy](https://post-quantum-crypto.hacking-lab.com:9483/compare.shtml)  
Configuration: [Apache](https://post-quantum-crypto.hacking-lab.com:9443/config.shtml?profile=b) · [NGINX](https://post-quantum-crypto.hacking-lab.com:9453/config.shtml?profile=b) · [HAProxy](https://post-quantum-crypto.hacking-lab.com:9463/config.shtml?profile=b) · [Traefik](https://post-quantum-crypto.hacking-lab.com:9473/config.shtml?profile=b) · [Caddy](https://post-quantum-crypto.hacking-lab.com:9483/config.shtml?profile=b)  
Traefik and Caddy use Go's crypto/tls. Traefik has no pure ML-KEM-1024, so its Profiles C and D use the
hybrid `SecP384r1MLKEM1024` ([traefik.md](recommendations/traefik.md)). Caddy accepts only `x25519mlkem768`, so
ML-KEM-1024 is not possible at all: its ports 9485 and 9486 run the closest configuration, and C
accepts browsers ([caddy.md](recommendations/caddy.md)).

The test servers use the self-signed lab CA, so browsers show *"Your connection is not private"*.
Because `hacking-lab.com` sends HSTS (`includeSubDomains; preload`), which covers every port of the
host, the usual *Proceed anyway* link is hidden. In Chrome, Edge or Brave, click on the warning page and
type `thisisunsafe` (no input field) to continue; in any browser, importing the lab CA (ideally in a
separate profile, removed after testing) is the clean way. Firefox and Safari have no bypass under HSTS.
The landing page explains this too.

For the command line, download the CA
from the landing page ([`ca-p384.crt`](https://post-quantum-crypto.hacking-lab.com/ca/ca-p384.crt) for A–C,
[`ca-bundle.crt`](https://post-quantum-crypto.hacking-lab.com/ca/ca-bundle.crt) for D's ML-DSA certificate) and pass it to OpenSSL:

```bash
curl -sO https://post-quantum-crypto.hacking-lab.com/ca/ca-p384.crt
```

```bash
echo | openssl s_client -connect post-quantum-crypto.hacking-lab.com:9444 -CAfile ca-p384.crt -groups X25519MLKEM768 -brief
```

Look for `Negotiated TLS1.3 group: X25519MLKEM768`; with `-groups X25519` the same port rejects the handshake.

## Repository layout

```
.
├── README.md
├── SHA256SUMS           # hashes of the collected source documents
├── docker-compose.yml   # PQC lab: all tested configs, one command
├── docker-compose.traefik.yml  # optional: publish the landing page through Traefik
├── docker/
│   ├── tools/           # lab PKI generator + handshake test matrix (OpenSSL 3.5)
│   ├── common/          # stylesheet, scripts and icons shared by all lab pages
│   ├── landing/         # landing page (nginx, port 80) linking all test environments
│   ├── apache/          # Apache httpd, profiles A–D on 9443–9446 + status/config/compare pages
│   ├── nginx/           # NGINX, profiles A–D on 9453–9456 + status/config/compare pages
│   ├── haproxy/         # HAProxy, profiles A–D on 9463–9466 + status/config/compare pages
│   ├── traefik/         # Traefik, profiles A–D on 9473–9476 (two instances) + pages backend
│   └── caddy/           # Caddy, profiles A–D on 9483–9486 (as far as possible) + status/config/compare pages
├── YYYY-MM-DD/          # source documents, filed by the date they were collected
│   └── <document>.pdf
└── recommendations/     # one file per product
    ├── apache.md
    ├── nginx.md
    ├── traefik.md
    ├── haproxy.md
    └── caddy.md
```

## Local PQC lab

The same lab as on the live test site. Every tested configuration runs locally with Docker, including a self-signed lab PKI
(ECDSA P-384 and ML-DSA-87 root CAs and server certificates):

```bash
docker compose up -d --build
```

On first start the `pki` service creates the CAs, certificates and keys in `./.pki/`
(git-ignored); later starts reuse them. Then the servers come up. The landing page is
http://localhost:8080 (context, links to every test environment, lab CA download); every server runs
the same four profiles, one port each:

| Profile | Apache httpd | NGINX | HAProxy | Traefik | Caddy | Browsers |
|---------|--------------|-------|---------|---------|-------|----------|
| A – Compatible (hybrid ML-KEM first, classical fallback) | [:9443](https://localhost:9443) | [:9453](https://localhost:9453) | [:9463](https://localhost:9463) | [:9473](https://localhost:9473) | [:9483](https://localhost:9483) | yes |
| B – Post-quantum for browsers (hybrid ML-KEM only) | [:9444](https://localhost:9444) | [:9454](https://localhost:9454) | [:9464](https://localhost:9464) | [:9474](https://localhost:9474) | [:9484](https://localhost:9484) | yes |
| C – Strict hybrid (ML-KEM-1024 only) | [:9445](https://localhost:9445) | [:9455](https://localhost:9455) | [:9465](https://localhost:9465) | [:9475](https://localhost:9475) | [:9485](https://localhost:9485) | no, needs OpenSSL ≥ 3.5 |
| D – CNSA 2.0 target (ML-KEM-1024 + ML-DSA-87) | [:9446](https://localhost:9446) | [:9456](https://localhost:9456) | [:9466](https://localhost:9466) | [:9476](https://localhost:9476) | [:9486](https://localhost:9486) | no, needs OpenSSL ≥ 3.5 |

Where a product cannot follow a profile exactly:

- **HAProxy:** D has no P-384 fallback certificate ([haproxy.md](recommendations/haproxy.md)).
- **Traefik:** C and D use the hybrid `SecP384r1MLKEM1024`; Go has no pure `MLKEM1024` ([traefik.md](recommendations/traefik.md)).
- **Caddy:** no ML-KEM-1024 at all, so C and D use ML-KEM-768 and C accepts browsers ([caddy.md](recommendations/caddy.md)).

Each page shows the TLS details of your own connection (protocol, cipher suite, OpenSSL version).
Apache's `mod_ssl` cannot report the key exchange group, so the Apache page derives it from the
profile; NGINX reports it in `$ssl_curve`, HAProxy in `ssl_fc_curve` and Caddy in its templates (`.Req.TLS.CurveID`),
so their pages show the group that was actually negotiated. The HAProxy page also shows the certificate it served. Traefik passes no TLS details to the
backend that serves its pages, so the Traefik page, like Apache's, derives the key exchange from the profile.
Each profile's menu also links to its **configuration** page
(https://localhost:9443/config.shtml?profile=a, `b`, `c`, `d`; NGINX on 9453, HAProxy on 9463, Traefik on 9473, Caddy on 9483), which shows the running
`<VirtualHost>`, `server {}`, `frontend` or Caddyfile site block or Traefik dynamic configuration with the PQC directives highlighted and explained. It is extracted from the config at image build.
**Compare profiles** (https://localhost:9443/compare.shtml, NGINX: :9453, HAProxy: :9463, Traefik: :9473, Caddy: :9483) puts A, B, C and D side by side and
highlights every setting that differs. File names on these pages link to the files in this repository,
and the PQC Lab logo leads back to the landing page.

Run the handshake test matrix (26–32 cases per product: expected groups and signature algorithms where a
profile should connect, rejections where it shouldn't; for NGINX, HAProxy and Caddy also that the status page
shows the negotiated group; exit code = number of failures):

```bash
docker compose run --rm test
```

```bash
docker compose run --rm test nginx      # or: apache, haproxy, traefik, caddy
```

Try it yourself with the bundled OpenSSL 3.5 client:

```bash
docker compose run --rm --entrypoint sh test -c 'echo | openssl s_client -connect apache:9443 -servername pqc.test -CAfile /pki/ca-bundle.crt -brief'
```

From the host. macOS's system curl (LibreSSL) has no ML-KEM: it gets Profile A through the classical
fallback, and is rejected by Profile B with a handshake failure, which is the hardening working as
intended. A curl linked against OpenSSL ≥ 3.5 (check `curl -V`) connects to both with `X25519MLKEM768`.

```bash
curl --cacert .pki/ca-p384.crt https://localhost:9443/
```

```bash
curl --cacert .pki/ca-p384.crt https://localhost:9444/
```

To see `X25519MLKEM768` in a browser, trust `.pki/ca-p384.crt` (macOS Keychain Access or
Firefox → Settings → Certificates → Import), open https://localhost:9443 and check DevTools →
Security. Remove the CA again afterwards: its key sits unprotected in `.pki/`.

### Public test host

By default the ports listen on `127.0.0.1` only. To run the lab on an internet host, create a
`.env` file next to `docker-compose.yml`:

```bash
PQC_BIND=0.0.0.0              # listen on all interfaces
PQC_HOSTNAME=pqc.example.com  # added to the server certificate (CN and SAN)
```

Then recreate the PKI so the certificate carries the hostname, and start:

```bash
docker compose run --rm pki --force && docker compose up -d --build
```

Open ports 9443–9446/tcp (Apache), 9453–9456/tcp (NGINX), 9463–9466/tcp (HAProxy), 9473–9476/tcp (Traefik) and
9483–9486/tcp (Caddy) in the host firewall. The test servers still use the self-signed lab CA,
so clients need `ca-p384.crt` (or `ca-bundle.crt` for Profile D's ML-DSA certificate). Never
distribute the CA key, and never use the lab PKI for anything but testing.

Put the landing page behind your TLS reverse proxy
(for example Traefik) as the site's root: it listens on container port 80, published on
`127.0.0.1:8080` (change with `PQC_LANDING_BIND` and `PQC_LANDING_PORT`). It also serves the lab's
public CA certificates at `/ca/ca-p384.crt` and `/ca/ca-bundle.crt` (never the keys).

With Traefik's Docker provider, `docker-compose.traefik.yml` adds the router labels and attaches the
landing page to Traefik's network (the `8080` port is then not published). In `.env`:

```bash
COMPOSE_FILE=docker-compose.yml:docker-compose.traefik.yml
PQC_TRAEFIK_NETWORK=transit           # external network Traefik uses (default: transit)
PQC_TRAEFIK_CERTRESOLVER=letsencrypt  # default: letsencrypt
PQC_TRAEFIK_ENTRYPOINT=websecure      # default: websecure
```

Traefik serves `https://$PQC_HOSTNAME/` with its own certificate. The Apache ports stay direct:
routing them through Traefik would make Traefik, not Apache, the TLS endpoint.
This is how the [live test site](#live-test-site) runs.

Other commands:

```bash
docker compose run --rm pki --force && docker compose restart   # new PKI
docker compose logs -f apache nginx haproxy traefik caddy        # server logs
docker compose down                                              # stop
```

## Sources

Each collected document is listed with its origin and SHA-256, so the copy in this
repo can be checked against the publisher's original.

| Date | Publisher | Document | Original | SHA-256 |
|------|-----------|----------|----------|---------|
| 2026-12-01 | NSA | [Immediate Actions to Push Toward Post-Quantum](2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf)<br><sub>Cybersecurity Advisory PP-26-4956, v1.0</sub> | [PDF](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF) · [Press release](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) | [`5a774073…`](SHA256SUMS) |

Full hashes are in [`SHA256SUMS`](SHA256SUMS). Verify all local copies with:

```bash
shasum -a 256 -c SHA256SUMS
```

Related: [NSA Post-Quantum Cryptography Resource Hub](https://www.nsa.gov/cybersecurity/post-quantum-cryptography-resource-hub/) ·
[ONCD/NSA/CISA joint statement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/)

### Notes on PP-26-4956

The advisory lists six actions, ordered so the quickest, broadest-reach wins come first:

1. **Inventory where cryptography is used.** Cover TLS, IPsec, SSH, PKI, code signing,
   Wi-Fi and identity credentials. Record the algorithms used for key establishment,
   signatures and certificates, and flag anything not approved under CNSA 2.0 or 1.0.
   Note product, version, owner and where each algorithm is used.
2. **Move TLS services to TLS 1.3 with approved crypto profiles.** Enable PQC where
   available (hybrid key exchange per the IETF spec), otherwise use the strongest
   approved classical options. Remove weak curves and deprecated DH groups. Use TLS 1.2
   with CNSA 1.0 only where 1.3 is impossible, and record servers that can do neither.
3. **Stand up PQC certificate authorities and roots of trust.** Build or obtain from
   providers the CA infrastructure that can process PQC, with RSA 3072 or P-384 as the
   base for roots in the meantime.
4. **Replace or reconfigure certificates, PKI and code signing.** Reissue certificates
   that use deprecated algorithms, re-sign software, firmware and update packages,
   remove old trust anchors, and track who owns each certificate and signing process.
5. **Update and upgrade software and firmware to enable PQC.** Apply vendor updates,
   prioritising widely deployed, internet-facing and shared systems; test first. Then
   configure products to use only the approved profile, and ask vendors about PQC
   readiness where no update exists.
6. **Triage non-upgradable systems and detect residual weak cryptography.** Write a
   mitigation plan (product, algorithm, criticality, path forward), use CNSA 1.0 as an
   interim step, isolate the systems, and monitor live traffic for legacy cryptography.

Known issues in the published v1.0 (verified identical to NSA's copy):

- Section 3 is titled "Stand up PQC CAs" but specifies RSA 3K / P-384 roots; footnote 3
  allows RSA 2K, below the 3072-bit minimum in its own Table II.
- Section 1 accepts P-384 *or P-521*; the CNSA 1.0 table lists only P-384.
- Section 2 (TLS) cites "IKE groups 22-24", which are IPsec, not TLS.
- Section 5 says "do not leave non-PQC defaults", while Section 6 recommends CNSA 1.0 as interim.
- Reference [2] is dated October 2026 but links to the 2022 FAQ v2.2; [3]'s title does not
  match its URL.
- Table II: "FIPS SP 800-56B" should be NIST SP 800-56B; FIPS 186-4 is superseded by 186-5.
- Purpose section says "super intelligence (SI)" where "signals intelligence" is expected.

## Scope of the recommendations

For each product, `recommendations/<product>.md` should answer:

1. **Minimum versions** of the product and its TLS library (OpenSSL, BoringSSL, AWS-LC,
   Go `crypto/tls`, …) that support ML-KEM key exchange.
2. **Key exchange config**: how to set the group list, for example the hybrid groups
   `X25519MLKEM768` (broad browser support) and `SecP384r1MLKEM1024` (closer to CNSA 2.0,
   which requires ML-KEM-1024), and the classical fallback as an opt-in only.
3. **Protocol and cipher config**: TLS 1.3 only (ML-KEM key exchange exists only in TLS 1.3);
   TLS 1.2 only as a documented legacy exception with CNSA 1.0 algorithms. AES-256-GCM / SHA-384.
4. **Certificates**: what the product supports today (ECDSA P-384, RSA ≥ 3072) and the status
   of ML-DSA certificates.
5. **Profiles**: the same four for every product, from most compatible to strictest:
   A *Compatible* (hybrid ML-KEM preferred, classical fallback), B *Post-quantum for browsers*
   (hybrid ML-KEM only), C *Strict hybrid* (ML-KEM-1024, CNSA 2.0 key establishment) and
   D *CNSA 2.0 target* (pure ML-KEM-1024 and ML-DSA-87 certificates).
6. **Verification**: commands to confirm the negotiated group, e.g.
   `openssl s_client -groups X25519MLKEM768 -connect host:443` with OpenSSL ≥ 3.5,
   and browser developer tools.

Every recommendation should cite its source and say which version it was tested with.

## Status

| Product | Recommendation | Tested | Lab |
|---------|----------------|--------|-----|
| Apache httpd | [recommendations/apache.md](recommendations/apache.md) | 2.4.71 / OpenSSL 3.5.9 | ports 9443–9446 · [live](https://post-quantum-crypto.hacking-lab.com:9443/) |
| NGINX | [recommendations/nginx.md](recommendations/nginx.md) | 1.31.10 / OpenSSL 3.5.9 | ports 9453–9456 · [live](https://post-quantum-crypto.hacking-lab.com:9453/) |
| Traefik | [recommendations/traefik.md](recommendations/traefik.md) | 3.8.0 / Go 1.27.4 | ports 9473–9476 · [live](https://post-quantum-crypto.hacking-lab.com:9473/) |
| HAProxy | [recommendations/haproxy.md](recommendations/haproxy.md) | 3.2.28 / OpenSSL 3.5.9 | ports 9463–9466 · [live](https://post-quantum-crypto.hacking-lab.com:9463/) |
| Caddy | [recommendations/caddy.md](recommendations/caddy.md) | 2.11.9 / Go 1.27.3 | ports 9483–9486 · [live](https://post-quantum-crypto.hacking-lab.com:9483/) · no ML-KEM-1024 |

## Disclaimer

Notes and recommendations here are personal working material, not official guidance.
Check against the cited sources and test before production use.
