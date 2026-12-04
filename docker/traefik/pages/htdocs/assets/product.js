// Product specifics for the shared lab scripts (lab.js, compare.js).
window.PQC_PRODUCT = {
  name: 'Traefik',
  configPort: '9473',
  directives: {
    protocol: 'minVersion',
    groups: 'curvePreferences',
    tls13: 'no option (Go)',
    tls12: 'cipherSuites',
    sigalgs: 'no option (Go)',
    cert: 'tls.certificates',
    order: 'no option (Go)',
    tickets: 'disableSessionTickets'
  },
  // Text for settings Traefik/Go cannot configure
  absent: {
    tls13: 'Go default: AES-128-GCM, AES-256-GCM, ChaCha20',
    sigalgs: 'Go default, by certificate type',
    order: 'Go chooses (AES-128 first with AES hardware)'
  },
  pqcDirectives: ['minVersion:', 'curvePreferences:', 'cipherSuites:', 'sniStrict:', 'disableSessionTickets:', 'certFile:', 'keyFile:', 'options:']
};
