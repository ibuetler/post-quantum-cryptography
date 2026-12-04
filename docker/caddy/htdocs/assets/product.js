// Product specifics for the shared lab scripts (lab.js, compare.js).
window.PQC_PRODUCT = {
  name: 'Caddy',
  configPort: '9483',
  directives: {
    protocol: 'protocols',
    groups: 'curves',
    tls13: 'not possible (Go)',
    tls12: 'ciphers',
    sigalgs: 'not possible (Go)',
    cert: 'tls',
    order: 'not possible (Go)',
    tickets: 'session_tickets (JSON only)'
  },
  // Text for settings Caddy/Go cannot configure
  absent: {
    tls13: 'Go default: AES-128-GCM, AES-256-GCM, ChaCha20',
    sigalgs: 'Go default, by certificate type',
    order: 'Go chooses (AES-128 first with AES hardware)'
  },
  pqcDirectives: ['protocols', 'curves', 'ciphers', 'tls']
};
