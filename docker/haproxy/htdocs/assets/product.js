// Product specifics for the shared lab scripts (lab.js, compare.js).
// HAProxy sets all TLS options on the bind line (or globally with ssl-default-bind-*).
window.PQC_PRODUCT = {
  name: 'HAProxy',
  configPort: '9463',
  directives: {
    protocol: 'bind … ssl-min-ver',
    groups: 'bind … curves',
    tls13: 'bind … ciphersuites',
    tls12: 'bind … ciphers',
    sigalgs: 'bind … sigalgs',
    cert: 'bind … crt',
    order: 'bind … prefer-client-ciphers',
    tickets: 'bind … no-tls-tickets'
  },
  orderAbsent: 'server order (HAProxy default)',
  pqcDirectives: ['bind', 'ssl-default-bind-options', 'ssl-default-bind-curves', 'ssl-default-bind-sigalgs',
                  'ssl-default-bind-ciphersuites', 'ssl-default-bind-ciphers', 'ssl-load-extra-del-ext']
};
