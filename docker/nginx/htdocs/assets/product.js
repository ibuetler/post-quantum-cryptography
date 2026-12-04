// Product specifics for the shared lab scripts (lab.js, compare.js).
window.PQC_PRODUCT = {
  name: 'NGINX',
  configPort: '9453',
  directives: {
    protocol: 'ssl_protocols',
    groups: 'ssl_ecdh_curve',
    tls13: 'ssl_conf_command Ciphersuites',
    tls12: 'ssl_ciphers',
    sigalgs: 'ssl_conf_command SignatureAlgorithms',
    cert: 'ssl_certificate',
    order: 'ssl_prefer_server_ciphers',
    tickets: 'ssl_session_tickets'
  },
  pqcDirectives: ['ssl_protocols', 'ssl_ecdh_curve', 'ssl_conf_command', 'ssl_ciphers', 'ssl_certificate',
                  'ssl_certificate_key', 'ssl_prefer_server_ciphers', 'ssl_session_tickets']
};
