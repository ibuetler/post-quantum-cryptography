# Post-Quantum Cryptography (PQC)

A working collection of sources, notes and **practical configuration recommendations**
for moving TLS-terminating software to post-quantum cryptography: web servers,
reverse proxies and load balancers such as Apache httpd, NGINX, Traefik, HAProxy and Caddy.

The goal is to turn advisories and standards (NSA, CISA, NIST, BSI, NCSC, IETF …) into
concrete, tested settings that an operator can apply and verify.

## Repository layout

```
.
├── README.md
├── YYYY-MM-DD/          # source documents, filed by the date they were collected
│   └── <document>.pdf
├── recommendations/     # one file per product (planned)
│   ├── apache.md
│   ├── nginx.md
│   ├── traefik.md
│   ├── haproxy.md
│   └── caddy.md
└── testing/             # how to verify a deployment (planned)
```

## Sources

Each collected document is listed with its origin and SHA-256, so the copy in this
repo can be checked against the publisher's original.

| Date | Document | Publisher | Source | SHA-256 |
|------|----------|-----------|--------|---------|
| 2026-12-01 | [Immediate Actions to Push Toward Post-Quantum (PP-26-4956, v1.0)](2026-12-04/CSA_Immediate_Actions_Push_Toward_PQC.pdf) | NSA | [media.defense.gov](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF) · [press release](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) | `5a77407358a0a585ac3821895e3aeba12503cc3f55a0ee152f4c0d1ebbce786a` |

Related: [NSA Post-Quantum Cryptography Resource Hub](https://www.nsa.gov/cybersecurity/post-quantum-cryptography-resource-hub/) ·
[ONCD/NSA/CISA joint statement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/)

### Notes on PP-26-4956

Six actions, quickest wins first: inventory cryptography → TLS 1.3 with approved
profiles → PQC CAs / roots of trust → reissue certificates and re-sign code →
update software/firmware to enable PQC → isolate and monitor what cannot be upgraded.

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
   which requires ML-KEM-1024), with a classical fallback.
3. **Protocol and cipher config**: TLS 1.3 preferred, TLS 1.2 only with CNSA 1.0 algorithms,
   AES-256-GCM / SHA-384.
4. **Certificates**: what the product supports today (ECDSA P-384, RSA ≥ 3072) and the status
   of ML-DSA certificates.
5. **Profiles**: a *compatible* profile (public websites) and a *strict* profile (CNSA-aligned,
   internal or national-security systems).
6. **Verification**: commands to confirm the negotiated group, e.g.
   `openssl s_client -groups X25519MLKEM768 -connect host:443` with OpenSSL ≥ 3.5,
   and browser developer tools.

Every recommendation should cite its source and say which version it was tested with.

## Status

| Product | Recommendation | Tested |
|---------|----------------|--------|
| Apache httpd | planned | – |
| NGINX | planned | – |
| Traefik | planned | – |
| HAProxy | planned | – |
| Caddy | planned | – |

## Disclaimer

Notes and recommendations here are personal working material, not official guidance.
Check against the cited sources and test before production use.
