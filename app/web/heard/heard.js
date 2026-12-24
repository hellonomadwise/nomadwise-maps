// The guest tells us whether a coliving home replied (migration 443).
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__';
  var out = document.getElementById('out');
  var key = new URLSearchParams(location.search).get('k') || '';
  var said = {};
  var OPTS = [['replied', 'Yes, they replied'], ['waiting', 'Not yet'], ['booked', 'I booked a room'], ['elsewhere', 'My plans changed']];

  function esc(t) { return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function web(u) { return /^https?:\/\//i.test(u || '') ? esc(u) : ''; }
  function rpc(name, body) {
    return fetch(URL_ + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); });
  }
  function stop(title, text) {
    out.innerHTML = '<div class="card"><h1>' + title + '</h1><p>' + text + '</p><a class="go" href="https://www.nomadwise.io/coliving">See all coliving homes</a></div>';
  }
  function reply(h, more) {
    if (h.answer === 'replied') return 'Good to hear. We hope it is the right place for you.';
    if (h.answer === 'booked') return 'Wonderful, enjoy your stay. If anything is not as you expected, reply to our email and we will help.';
    if (h.answer === 'elsewhere') return 'Thank you for telling us. You do not need to do anything else.';
    if (h.answer === 'waiting') {
      return (h.reminded ? 'Sorry about the wait. We have reminded ' + esc(h.name) + ' and asked them to reply to you, even if the room is taken.'
        : 'Sorry about the wait. We will chase ' + esc(h.name) + ' for you.') +
        (web(h.website) ? ' You can also reach them on <a href="' + web(h.website) + '" target="_blank" rel="noopener">their website</a>.' : '') +
        (more ? ' Meanwhile, <a href="' + web(more.url) + '" target="_blank" rel="noopener">here are other homes in ' + esc(more.name) + '</a>.' : '');
    }
    return '';
  }
  function draw(d) {
    var H = (d && d.homes) || [];
    if (!H.length) return stop('This link has ended', 'If you are still looking for a room, reply to our email and we will help.');
    out.innerHTML = '<div class="card"><h1>' + (d.first ? 'Hi ' + esc(d.first) + '. ' : '') + 'Have you heard back?</h1><p style="margin:0">One tap tells us. If a home has not replied, we remind them for you.</p></div>' +
      H.map(function (h) {
        var t = reply(h, d.more);
        return '<section class="card" data-id="' + esc(h.id) + '"><h2>' + esc(h.name) + '</h2><p class="room">' + esc(h.room) + '</p><div class="opts">' +
          OPTS.map(function (o) { return '<button type="button" data-a="' + o[0] + '" aria-pressed="' + (h.answer === o[0]) + '">' + o[1] + '</button>'; }).join('') +
          '</div>' + (said[h.id] ? '<p class="say" role="alert">' + said[h.id] + '</p>' : t ? '<p class="say" role="status">' + t + '</p>' : '') + '</section>';
      }).join('');
  }
  if (!/^[0-9a-f-]{36}$/i.test(key)) return stop('That link is not complete', 'Please open it again from our email.');
  rpc('coliving_heard', { p_token: key }).then(draw, function () { stop('That did not work', 'Please try again in a moment, or simply reply to our email.'); });
  out.addEventListener('click', function (e) {
    var b = e.target.closest('button[data-a]'); if (!b) return;
    var id = b.closest('[data-id]').getAttribute('data-id');
    [].forEach.call(out.querySelectorAll('button'), function (x) { x.disabled = true; });
    said = {};
    rpc('coliving_heard_answer', { p_token: key, p_enquiry: id, p_answer: b.getAttribute('data-a') }).then(draw, function () {
      [].forEach.call(out.querySelectorAll('button'), function (x) { x.disabled = false; });
      var c = b.closest('section'), s = c.querySelector('.say') || c.appendChild(document.createElement('p'));
      s.className = 'say'; s.setAttribute('role', 'alert'); s.textContent = 'That did not save. Please try again, or simply reply to our email.';
    });
  });
})();
