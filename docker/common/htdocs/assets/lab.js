// PQC lab: profile menus and config highlighting. Shared by all products; the product specifics
// (ports, directive names) come from /assets/product.js (window.PQC_PRODUCT).
(function () {
  var PRODUCT = window.PQC_PRODUCT || {};
  // Config and compare pages are always served from Profile A's port: browsers cannot connect to C and D.
  var CONFIG_PORT = PRODUCT.configPort || location.port;
  var host = location.hostname;
  var params = new URLSearchParams(location.search);
  var onConfig = location.pathname.indexOf('/config') === 0;
  var onCompare = location.pathname.indexOf('/compare') === 0;
  var current = onConfig ? (params.get('profile') || 'a') : null;

  // Landing page: behind the reverse proxy on the public host, http://localhost:8080 in a local lab.
  var home = document.querySelector('[data-kind=home]');
  if (home) home.href = (host === 'localhost' || host === '127.0.0.1') ? 'http://' + host + ':8080/' : 'https://' + host + '/';

  var compare = document.querySelector('[data-kind=compare]');
  if (compare) {
    compare.href = 'https://' + host + ':' + CONFIG_PORT + '/compare.shtml';
    if (onCompare) compare.setAttribute('aria-current', 'page');
  }

  document.querySelectorAll('.menu').forEach(function (menu) {
    var p = menu.dataset.profile, port = menu.dataset.port;
    if (!onConfig && !onCompare && port === location.port) current = p;
    menu.querySelector('[data-kind=status]').href = 'https://' + host + ':' + port + '/';
    menu.querySelector('[data-kind=config]').href = 'https://' + host + ':' + CONFIG_PORT + '/config.shtml?profile=' + p;
  });

  document.querySelectorAll('.menu').forEach(function (menu) {
    if (menu.dataset.profile !== current) return;
    menu.querySelector('summary').setAttribute('aria-current', 'page');
    menu.querySelector('[data-kind=' + (onConfig ? 'config' : 'status') + ']').setAttribute('aria-current', 'page');
  });

  // One menu open at a time; close on outside click or Escape.
  document.querySelectorAll('.menu').forEach(function (menu) {
    menu.addEventListener('toggle', function () {
      if (!menu.open) return;
      document.querySelectorAll('.menu[open]').forEach(function (m) { if (m !== menu) m.open = false; });
    });
  });
  document.addEventListener('click', function (e) {
    document.querySelectorAll('.menu[open]').forEach(function (m) { if (!m.contains(e.target)) m.open = false; });
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') document.querySelectorAll('.menu[open]').forEach(function (m) { m.open = false; m.querySelector('summary').focus(); });
  });

  // Config highlighting: comments, directives, blocks (<VirtualHost>, server {, }); PQC-relevant lines get a marker.
  var PQC = new RegExp('^(' + (PRODUCT.pqcDirectives || []).join('|') + ')$');
  function esc(t) { return t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  document.querySelectorAll('pre.config').forEach(function (pre) {
    var text = pre.textContent.replace(/^\n+|\s+$/g, '');
    pre.dataset.raw = text;
    pre.innerHTML = text.split('\n').map(function (line) {
      var m = line.match(/^(\s*)(\S+)(.*)$/);
      if (!m) return '<span class="ln"> </span>';
      if (m[2].charAt(0) === '#') return '<span class="ln"><span class="c">' + esc(line) + '</span></span>';
      if (m[2].charAt(0) === '<' || m[2] === '}' || /\{\s*$/.test(line)) return '<span class="ln">' + m[1] + '<span class="t">' + esc(m[2] + m[3]) + '</span></span>';
      return '<span class="ln' + (PQC.test(m[2]) ? ' pqc' : '') + '">' + m[1] + '<span class="d">' + esc(m[2]) + '</span>' + esc(m[3]) + '</span>';
    }).join('');
  });
  document.querySelectorAll('.copy').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var pre = document.getElementById(btn.dataset.target);
      navigator.clipboard.writeText(pre.dataset.raw + '\n').then(function () {
        btn.textContent = 'Copied'; setTimeout(function () { btn.textContent = 'Copy'; }, 1500);
      });
    });
  });

  // Host names in example commands
  document.querySelectorAll('.host').forEach(function (el) { el.textContent = host; });

  // Amber status dot for anything older than TLS 1.3.
  var proto = document.getElementById('proto');
  if (proto && proto.textContent.trim() !== 'TLSv1.3') document.getElementById('proto-dot').className = 'dot state-warn';
})();
