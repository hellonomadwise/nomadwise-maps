// One visitor to the coliving pages, step by step (migration 470).
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__';
  var out = document.getElementById('out');
  var key = new URLSearchParams(location.search).get('v') || '';
  var ALL = '<a class="all" href="/?admin=centre&amp;show=visitors">See all visitors</a>';
  var KIND = { person: 'A real visitor', robot: 'Probably a robot', unsure: 'Cannot tell yet', us: 'One of us' };
  var tries = 0, busy = false, last = '';
  var I = {
    'in': '<path d="M4 12h12M11 6l6 6-6 6"/>', out: '<path d="M15 4h4v16h-4M4 12h10M10 8l4 4-4 4"/>',
    pic: '<rect x="4" y="5" width="16" height="14" rx="2"/><path d="M4 16l5-5 5 5 2-2 4 4"/>',
    page: '<rect x="5" y="3" width="14" height="18" rx="2"/><path d="M9 8h6M9 12h6"/>',
    find: '<circle cx="11" cy="11" r="6"/><path d="M20 20l-4.5-4.5"/>',
    ask: '<path d="M4 5h16v11H9l-5 4z"/>', link: '<path d="M14 4h6v6M20 4l-9 9M18 14v6H4V6h6"/>',
    map: '<path d="M12 21s7-6.2 7-11a7 7 0 0 0-14 0c0 4.8 7 11 7 11z"/><circle cx="12" cy="10" r="2.5"/>',
    dot: '<circle cx="12" cy="12" r="3"/>'
  };

  function esc(t) { return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function rpc(name, body) {
    return fetch(URL_ + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); });
  }
  function stop(title, text) { out.innerHTML = '<div class="card"><h1>' + title + '</h1><p class="mut">' + text + '</p></div>' + ALL; }
  function london(d) { return d.toLocaleDateString('en-CA', { timeZone: 'Europe/London' }); }
  function day(iso) {
    var d = new Date(iso), k = london(d);
    if (k === london(new Date())) return 'Today';
    if (k === london(new Date(Date.now() - 864e5))) return 'Yesterday';
    return d.toLocaleDateString('en-GB', { timeZone: 'Europe/London', weekday: 'long', day: 'numeric', month: 'long' });
  }
  function short(s) { return s < 120 ? s + ' sec' : Math.round(s / 60) + ' min'; }

  function draw(D) {
    var S = D.steps || [], none = !S.length;
    out.innerHTML = '<div class="card"><h1>' + (none ? 'Just arrived' : esc(D.who)) + '</h1><p class="mut">' + day(D.started) + ', ' + esc(D.time) + ' UK time.' +
      (none ? '' : ' ' + esc(D.source) + '.') + (D.before ? ' Has been here ' + (D.before === 1 ? 'once' : D.before + ' times') + ' before.' : '') + '</p>' +
      (KIND[D.kind] ? '<span class="kind ' + D.kind + '">' + (D.kind === 'unsure' && !D.here ? 'Cannot tell' : KIND[D.kind]) + '</span>' : '') +
      (D.here ? '<span class="now">Here now. This page fills in as they go.</span>' : '') +
      (D.why && D.kind !== 'us' ? '<p class="mut why">' + esc(D.why) + '</p>' : '') +
      (none ? '' : '<p class="sum">' + esc(D.summary) + '</p><div class="st"><div><b>' + short(D.secs) + '</b>on the site</div><div><b>' + D.pages + '</b>' + (D.pages === 1 ? 'page' : 'pages') +
        '</div><div><b>' + D.requests + '</b>' + (D.requests === 1 ? 'request' : 'requests') + '</div></div>') + '</div>' +
      (none ? '' : '<h2>What they did</h2><div class="card"><ol>' + S.map(function (s) {
        return '<li><span class="t">' + esc(s.t) + '</span><span class="d' + (s.i === 'out' ? ' g' : '') + '"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
          (I[s.i] || I.dot) + '</svg></span><span class="x">' + esc(s.x) + (s.n ? ' <b>' + esc(s.n) + '</b>' : '') + (s.s ? '<small>' + esc(s.s) + '</small>' : '') + '</span></li>';
      }).join('') + '</ol></div>') + ALL +
      (D.ours ? '<div class="card" style="margin-top:12px"><p class="mut">Marked as one of us. No more alerts from this browser, and it is left out of the list and the email.</p><button type="button" data-ours="0">Undo</button></div>'
        : '<button type="button" data-ours="1">This was me or Leonie</button>');
  }
  function load() {
    if (busy) return;
    busy = true;
    rpc('coliving_visit_page', { p_key: key }).then(function (D) {
      busy = false;
      if (!D) return stop('This visit was not found', 'The link may be incomplete. The full list is in the control centre.');
      var now = JSON.stringify(D);
      if (now !== last) { last = now; draw(D); }
      if (D.here && ++tries < 90) setTimeout(next, 20000);
    }).catch(function () {
      busy = false;
      if (last) { if (++tries < 90) setTimeout(next, 20000); return; }
      stop('This could not be loaded', 'Please check your connection and open it again.');
    });
  }
  function next() {
    if (!document.hidden) return load();
    document.addEventListener('visibilitychange', function once() {
      if (document.hidden) return;
      document.removeEventListener('visibilitychange', once);
      load();
    });
  }
  out.addEventListener('click', function (e) {
    var b = e.target.closest('button[data-ours]');
    if (!b) return;
    b.disabled = true;
    rpc('coliving_visit_mark', { p_key: key, p_ours: b.getAttribute('data-ours') === '1' }).then(function () { last = ''; load(); })
      .catch(function () { b.disabled = false; b.textContent = 'That was not saved. Try again'; });
  });
  if (!/^[0-9a-f]{32}$/.test(key)) return stop('That link is not complete', 'Please open it again from the alert.');
  load();
})();
