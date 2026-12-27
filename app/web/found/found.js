// The guest tells us whether a space replied to their request (migration 462).
(function () {
  'use strict';
  var URL_ = '__NW_SUPABASE_URL__', KEY = '__NW_SUPABASE_KEY__';
  var out = document.getElementById('out');
  var q = new URLSearchParams(location.search), key = q.get('k') || '';
  var pick = /^(none|going|deciding|elsewhere)$/.test(q.get('a') || '') ? q.get('a') : '';
  var D = null, ids = null;

  function esc(t) { return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function rpc(name, body) {
    return fetch(URL_ + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); });
  }
  function stop(title, text) {
    out.innerHTML = '<div class="card"><h1 class="tight">' + title + '</h1><p>' + text + '</p><a class="go" href="https://www.nomadwise.io/coworking">Find a space</a></div>';
  }
  function names(l) {
    l = l.map(function (s) { return s.name; });
    return l.length < 2 ? l[0] || '' : l.slice(0, -1).join(', ') + ' and ' + l[l.length - 1];
  }
  function one() { return D.spaces.length === 1; }
  function chosen() { return D.spaces.filter(function (s) { return ids.indexOf(s.id) >= 0; }); }

  function form(err) {
    var S = D.spaces, n = names(S);
    var opts = [['none', 'No reply yet'], ['going', one() ? 'Yes, and I am going with them' : 'Yes, and I am going with one of them'],
      ['deciding', 'Yes, still deciding'], ['elsewhere', 'I went somewhere else']];
    var who = '';
    if (!one() && (pick === 'none' || pick === 'going')) {
      who = '<fieldset class="who"><legend>' + (pick === 'none' ? 'Who should we remind?' : 'Which one?') + '</legend>' +
        S.map(function (s) {
          return '<label><input type="' + (pick === 'none' ? 'checkbox' : 'radio') + '" name="who" value="' + esc(s.id) + '"' + (ids.indexOf(s.id) >= 0 ? ' checked' : '') + '>' + esc(s.name) + '</label>';
        }).join('') + '</fieldset>';
    }
    var c = chosen();
    var say = pick === 'none' && c.length ? 'We will remind ' + esc(names(c)) + ' for you today, and ask them to write to you directly.' : '';
    out.innerHTML = '<div class="card"><h1>' + (one() ? 'Did ' + esc(n) + ' reply?' : 'Did they reply to you?') + '</h1><div class="opts" role="group" aria-label="Your answer">' +
      opts.map(function (o) { return '<button type="button" data-a="' + o[0] + '" aria-pressed="' + (pick === o[0]) + '">' + o[1] + '</button>'; }).join('') + '</div>' + who +
      (say ? '<p class="say">' + say + '</p>' : '') + (err ? '<p class="say" role="alert">' + err + '</p>' : '') +
      (pick ? '<button type="button" class="go">Send my answer</button>' : '') + '</div>';
  }
  function thanks() {
    var near = D.near && /^https:\/\/www\.nomadwise\.io\//.test(D.near.url) ? D.near : null, t, x;
    if (pick === 'none') {
      var done = chosen().filter(function (s) { return s.reminded; }), rest = chosen().filter(function (s) { return !s.reminded; });
      t = 'Thank you';
      x = (done.length ? 'We have reminded ' + esc(names(done)) + ' and asked them to write to you directly.' : '') +
        (rest.length ? (done.length ? ' ' : '') + 'We will remind ' + esc(names(rest)) + ' for you.' : '');
    } else if (pick === 'going') { t = 'Good to hear'; x = 'We hope you enjoy working there. If anything is not as you expected, reply to our email and we will help.'; near = null; }
    else if (pick === 'deciding') { t = 'Thank you'; x = 'Take your time. If you have a question, simply reply to our email.'; }
    else { t = 'Thank you for telling us'; x = 'You do not need to do anything else.'; near = null; }
    out.innerHTML = '<div class="card"><h1 class="tight" tabindex="-1">' + t + '</h1><p' + (near ? '' : ' style="margin:0"') + '>' + x + '</p>' +
      (near ? '<a class="go" href="' + esc(near.url) + '">See other spaces in ' + esc(near.name) + '</a>' : '') + '</div>';
    out.querySelector('h1').focus();
  }
  if (!/^[0-9a-f-]{36}$/i.test(key)) return stop('That link is not complete', 'Please open it again from our email.');
  function load(d) {
    if (!d || !d.spaces || !d.spaces.length) return stop('This link has ended', 'If you are still looking for a place to work, reply to our email and we will help.');
    D = d;
    ids = pick === 'none' || one() ? D.spaces.map(function (s) { return s.id; }) : [];
    form();
  }
  rpc('enquiry_reply_view', { p_token: key }).then(load, function () { stop('That did not work', 'Please try again in a moment, or simply reply to our email.'); });
  out.addEventListener('change', function (e) {
    if (e.target.name !== 'who') return;
    ids = [].slice.call(out.querySelectorAll('[name=who]:checked')).map(function (i) { return i.value; });
    form();
    var f = out.querySelector('[name=who][value="' + e.target.value + '"]'); if (f) f.focus();
  });
  out.addEventListener('click', function (e) {
    var b = e.target.closest('button'); if (!b) return;
    var a = b.getAttribute('data-a');
    if (a) {
      pick = a;
      ids = a === 'none' || one() ? D.spaces.map(function (s) { return s.id; }) : [];
      form(); var again = out.querySelector('[data-a="' + a + '"]'); if (again) again.focus();
      return;
    }
    if (!b.classList.contains('go')) return;
    if ((pick === 'none' || pick === 'going') && !ids.length) return form('Please choose one of the spaces.');
    b.disabled = true;
    rpc('enquiry_reply_answer', { p_token: key, p_choice: pick, p_ids: pick === 'none' || pick === 'going' ? ids : null }).then(function (d) { D = d || D; thanks(); }, function () {
      form('That did not save. Please try again, or simply reply to our email.');
    });
  });
})();
