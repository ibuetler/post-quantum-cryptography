// Product specifics for the shared lab scripts (lab.js, compare.js).
window.PQC_PRODUCT = {
  name: 'Apache',
  configPort: '9443',
  directives: {
    protocol: 'SSLProtocol',
    groups: 'SSLOpenSSLConfCmd Groups',
    tls13: 'SSLCipherSuite TLSv1.3',
    tls12: 'SSLCipherSuite',
    sigalgs: 'SSLOpenSSLConfCmd SignatureAlgorithms',
    cert: 'SSLCertificateFile',
    order: 'SSLHonorCipherOrder',
    tickets: 'SSLSessionTickets'
  },
  pqcDirectives: ['SSLProtocol', 'SSLCipherSuite', 'SSLOpenSSLConfCmd', 'SSLCertificateFile',
                  'SSLCertificateKeyFile', 'SSLHonorCipherOrder', 'SSLSessionTickets']
};
