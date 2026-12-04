// PQC lab: compare page. Builds the configuration rows from /config/profile-{a,b,c,d}.tsv
// (extracted from the running server config at image build) and highlights differences.
// Directive names per product come from /assets/product.js (window.PQC_PRODUCT.directives);
// PQC_PRODUCT.absent overrides the text for settings the product cannot configure.
(function () {
  var PROFILES = ['a', 'b', 'c', 'd'];
  var PRODUCT = window.PQC_PRODUCT || {};
  var D = PRODUCT.directives || {};

  var CERT_NAMES = { 'server-p384.crt': 'ECDSA P-384', 'server-rsa3072.crt': 'RSA 3072', 'server-mldsa87.crt': 'ML-DSA-87' };

  // Row definitions: key in the TSV, label, how to split into tokens, text when the directive is absent.
  var ROWS = [
    // "-all +TLSv1.3" (Apache) or "TLSv1.3" (NGINX): keep the enabled versions
    { key: 'protocol', label: 'TLS versions', directive: D.protocol,
      tokens: function (v) { return v.split(/\s+/).filter(function (t) { return /^\+?TLSv/.test(t); }).map(function (t) { return t.replace(/^\+/, '').replace('TLSv', 'TLS '); }); } },
    { key: 'groups', label: 'Key exchange groups', directive: D.groups, note: 'in preference order',
      tokens: function (v) { return v.split(':'); } },
    { key: 'tls13', label: 'TLS 1.3 cipher suites', directive: D.tls13,
      tokens: function (v) { return v.split(':'); } },
    { key: 'tls12', label: 'TLS 1.2 cipher suites', directive: D.tls12,
      tokens: function (v) { return v.split(':'); },
      absent: function (data) { return /TLS 1\.2/.test((data.protocol || []).join(' ')) ? 'not set (OpenSSL default)' : 'not used (TLS 1.2 disabled)'; } },
    { key: 'sigalgs', label: 'Signature algorithms', directive: D.sigalgs,
      tokens: function (v) { return v.split(':'); },
      absent: function () { return 'not restricted (OpenSSL default)'; } },
    { key: 'cert', label: 'Certificates', directive: D.cert, multi: true,
      tokens: function (v) { var f = v.split('/').pop(); return [CERT_NAMES[f] || f]; } },
    { key: 'order', label: 'Server cipher order', directive: D.order,
      tokens: function (v) { return [v]; },
      absent: function () { return PRODUCT.orderAbsent || 'off (' + (PRODUCT.name || 'server') + ' default)'; },
      // Not setting it means "off", so an absent value is compared as "off".
      effective: ['off'] },
    { key: 'tickets', label: 'Session tickets', directive: D.tickets,
      tokens: function (v) { return [v]; } }
  ];

  function isPQ(token) { return /MLKEM|ML-DSA|mldsa/i.test(token); }

  function parse(tsv) {
    var raw = {};
    tsv.split('\n').forEach(function (line) {
      var i = line.indexOf('\t');
      if (i < 0) return;
      var k = line.slice(0, i), v = line.slice(i + 1).trim();
      (raw[k] = raw[k] || []).push(v);
    });
    var data = {};
    ROWS.forEach(function (row) {
      if (!raw[row.key]) return;
      data[row.key] = raw[row.key].reduce(function (acc, v) { return acc.concat(row.tokens(v)); }, []);
    });
    return data;
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function render(all) {
    var body = document.getElementById('config-rows');
    body.querySelectorAll('tr:not(.section)').forEach(function (tr) { tr.remove(); });

    ROWS.forEach(function (row) {
      var lists = PROFILES.map(function (p) { return all[p][row.key] || null; });
      var eff = lists.map(function (l) { return l || row.effective || null; });
      var keys = eff.map(function (l) { return l ? l.join('|') : '-'; });
      var differs = keys.some(function (k) { return k !== keys[0]; });
      // A token is "common" when every profile has it; everything else is highlighted.
      var common = function (t) { return eff.every(function (l) { return l && l.indexOf(t) >= 0; }); };

      var tr = el('tr', differs ? 'differs' : 'same');
      var th = el('th');
      th.appendChild(document.createTextNode(row.label));
      th.appendChild(el('small', null, row.directive + (row.note ? ' · ' + row.note : '')));
      tr.appendChild(th);

      PROFILES.forEach(function (p, i) {
        var td = el('td');
        var list = lists[i];
        if (!list) {
          td.appendChild(el('span', 'absent', (PRODUCT.absent && PRODUCT.absent[row.key]) || (row.absent ? row.absent(all[p]) : 'not set')));
        } else {
          var wrap = el('div', 'toks');
          list.forEach(function (t) {
            var chip = el('span', 'tok' + (common(t) ? '' : ' diff') + (isPQ(t) ? ' pq' : ''));
            if (isPQ(t)) chip.appendChild(el('b', null, 'PQ'));
            // Allow long names (TLS_CHACHA20_POLY1305_SHA256) to break after "_" so four columns fit
            var name = el('span', 'tok-name');
            t.split(/(?<=_)/).forEach(function (part, i) {
              if (i) name.appendChild(document.createElement('wbr'));
              name.appendChild(document.createTextNode(part));
            });
            chip.appendChild(name);
            wrap.appendChild(chip);
          });
          td.appendChild(wrap);
        }
        tr.appendChild(td);
      });
      body.appendChild(tr);
    });
  }

  // Profile column headers link to each profile's configuration page.
  document.querySelectorAll('[data-cfg]').forEach(function (a) {
    a.href = '/config.shtml?profile=' + a.dataset.cfg;
  });

  var toggle = document.getElementById('only-diff');
  toggle.addEventListener('change', function () {
    document.getElementById('compare').classList.toggle('only-diff', toggle.checked);
  });

  Promise.all(PROFILES.map(function (p) {
    return fetch('/config/profile-' + p + '.tsv', { cache: 'no-store' }).then(function (r) {
      if (!r.ok) throw new Error('profile-' + p + '.tsv: HTTP ' + r.status);
      return r.text();
    });
  })).then(function (texts) {
    var all = {};
    PROFILES.forEach(function (p, i) { all[p] = parse(texts[i]); });
    render(all);
  }).catch(function (err) {
    document.querySelector('#config-rows .loading').textContent = 'Could not load configuration: ' + err.message;
  });
})();
