// PQC lab landing page: point the test environment links at this host's lab ports
// (works on the public host and on a local "docker compose up").
(function () {
  var host = location.hostname;
  document.querySelectorAll('a[data-port]').forEach(function (a) {
    a.href = 'https://' + host + ':' + a.dataset.port + (a.dataset.path || '/');
  });
  document.querySelectorAll('.host').forEach(function (el) { el.textContent = host; });
})();
