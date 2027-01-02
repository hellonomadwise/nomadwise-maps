/* The coliving listing page (Jonathan, 22 Dec 2026). prices.js loads this
   only for a coliving home and hands over its own page helpers as A. */
window.__nwColiving = function (raw, A) {
  'use strict';
  var c = raw.coliving, esc = A.esc, S = A.S, D = document, R = c.rooms || [], name = raw.space;
  var q = function (s, r) { return (r || D).querySelector(s); }, all = function (s) { return [].slice.call(D.querySelectorAll(s)); };
  var I = function (p) { return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + p + '</svg>'; };
  var IC = { size: I('<path d="M4 9V4h5M20 15v5h-5M4 4l6 6M20 20l-6-6"/>'), bath: I('<path d="M4 12h16v3a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4zM6 12V6a2 2 0 0 1 4 0"/>'),
    cal: I('<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M4 10h16M8 3v4M16 3v4"/>'), clock: I('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    bed: I('<path d="M3 18v-6h18v6M3 15h18M5 12V7h14v5"/>'), ok: I('<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
    bunk: I('<path d="M4 4v16M20 4v16M4 9h16M4 17h16M7 9V6.5h5V9M7 17v-2.5h5V17"/>'), ppl: I('<circle cx="9" cy="8" r="3.5"/><path d="M3 20v-1a5 5 0 0 1 5-5h2a5 5 0 0 1 5 5v1M16 4.7a3.5 3.5 0 0 1 0 6.6M21 20v-1a5 5 0 0 0-3.5-4.8"/>') };
  // Who a room is for and who its price is for (migration 455): only where the home's own site says so.
  // A bed in a shared room (migration 456) sits in its own group and never sets the main price.
  var OWNR = R.filter(function (r) { return !r.dorm; }), DORM = R.filter(function (r) { return r.dorm; }), MAIN = OWNR.length ? OWNR : DORM;
  var zz = function (r) { return !r.dorm && r.sleeps ? 'Sleeps ' + (r.sleeps > 2 ? 'up to ' : '') + r.sleeps : ''; };
  var who = function (r) { return r.price != null && r.dorm ? '1 bed' : r.price == null || !r['for'] ? '' : r['for'] === 1 ? '1 person' : r['for'] + ' people'; };
  var M = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  var now = new Date(), iso = now.getFullYear() + '-' + ('0' + (now.getMonth() + 1)).slice(-2) + '-' + ('0' + now.getDate()).slice(-2);
  var day = function (d) { var p = String(d).split('-'); return +p[2] + ' ' + M[p[1] - 1] + ' ' + p[0]; };
  var free = function (r) { return r.full ? 'Taken for now' : !r.free_from ? '' : r.free_from <= iso ? 'Available now' : 'Free from ' + day(r.free_from); };
  var cash = function (r) { return r.price == null ? 'Price on request' : ({ EUR: '\u20ac', GBP: '\u00a3', USD: 'US$' }[r.currency] || r.currency + ' ') + Number(r.price).toLocaleString('en-GB', r.price % 1 ? { minimumFractionDigits: 2, maximumFractionDigits: 2 } : {}); };
  // A home that prices by quote (Luzia, 23 Dec 2026) says so; nothing is ever worked out from a nightly price.
  // Some homes price by the night or week (migration 435): shown as they write it, never worked out by the month.
  // "Price on request" is a note, not a price: small and grey (Jonathan, 2 Jan 2027).
  var NOP = ' class="nwc-nop"';
  var pm = function (r) { return r.price == null ? '' : r.per === 'night' ? ' a night' : r.per === 'week' ? ' a week' : r.per === '4 weeks' ? ' for 4 weeks' : ' a month'; };
  var host = q('.left-column .div-block-80'); if (!host) return;
  // A home's own page (/coliving/<slug>, 23 Dec 2026) carries its name,
  // photos and words from Webflow; the parts the shared layout works on
  // are added here: the map, the claim link and the website row.
  var OWN = !A.preview && !!q('[data-cl=page]'), side = q('.listings-5th-col.directory');
  if (OWN) {
    var mapAt = 'https://www.google.com/maps?q=' + raw.lat + ',' + raw.lng + '&z=16&output=embed';
    ['map-div-main', 'map-div-mobile'].forEach(function (k) {
      var m = D.createElement('div'); m.className = k;
      m.innerHTML = '<div><iframe title="Map of ' + esc(name) + '" loading="lazy" width="100%" style="border:0;display:block;width:100%" src="' + esc(mapAt) + '"></iframe></div>';
      host.appendChild(m);
    });
    // A home with an owner is not asked to be claimed (migration 481).
    if (c.owned) [].forEach.call(D.querySelectorAll('.claim-banner,.claim-line,.claim-line-sidebar'), function (x) { x.classList.add('w-condition-invisible'); });
    var cl = q('.claim-line-sidebar a'); if (cl) cl.href = 'https://nomadmaps.io/?claim=' + encodeURIComponent(A.slug) + '&from=' + encodeURIComponent(location.pathname);
    // Every website link carries our tracking (c.site, migration 464).
    var web = q('[data-cl=site]'), wh = c.site || (web ? web.getAttribute('href') || '' : '');
    if (side && /^https?:/i.test(wh)) {
      var pw = D.createElement('div'); pw.className = 'place_wrapper';
      pw.innerHTML = '<div class="modal-link-circles-container-5th"><a href="' + esc(wh) + '" rel="nofollow noopener"></a></div>'; side.appendChild(pw);
    }
  }

  // Nomadwise Premium (Jonathan, 28 Dec 2026): badges, a website button, an
  // offer and direct links, with no partner banners and no other places.
  var SHOW = /[?&]show=sent(&|$)/.test(location.search || '');
  var PM = !!c.premium, OF = c.offer && c.offer.title ? c.offer : null;
  A.styles();
  var st = D.createElement('style');
  st.textContent = '.nwc{font-family:Roboto,sans-serif;color:#2C2C2C;margin:0 0 28px}.nwc h2{margin:0 0 12px;font:700 20px/1.3 Roboto,sans-serif}.nwc p{margin:0 0 10px;font-size:15px;line-height:1.6;color:#444B53}' +
    '.nwc svg{flex:0 0 16px;width:16px;height:16px;color:#FF444F}.nwc ul,.nwc-key ul{list-style:none;margin:0;padding:0}.nwc li,.nwc-key li{display:flex;align-items:center;gap:8px;margin:0 0 6px;font-size:14px;line-height:1.45}' +
    '.nwc-key svg{flex:0 0 16px;width:16px;height:16px;color:#FF444F}.nwc-key .nwv2-pr b{font-size:26px}.nwc-key li{margin:0 0 8px}' +
    '.nwc-tags{display:flex;flex-wrap:wrap;gap:8px}.nwc-tags span{display:flex;align-items:center;gap:8px;padding:8px 12px;border-radius:8px;background:#FFF1F2;font-size:14px;font-weight:500}' +
    '.nwc-tags span.nwc-no{background:#F1F2F4;color:#5B636E}.nwc-tags .nwc-no svg{color:#8A9099}' +
    '.nwc ul.nwc-in{display:grid;grid-template-columns:1fr 1fr;gap:4px 18px;border:1px solid #E3E5E8;border-radius:8px;padding:16px 18px 10px}' +
    '.nwc-t{border:1px solid #E3E5E8;border-radius:8px;overflow:hidden}.nwc-r{display:grid;grid-template-columns:minmax(0,1fr) 116px 100px;border-top:1px solid #EEF0F2}.nwc-r:first-child{border-top:0}' +
    '.nwc-r>div{padding:14px 16px}.nwc-r>div+div{border-left:1px solid #EEF0F2}.nwc-hd>div{padding:10px 16px;background:#F7F8FA;font-size:12.5px;font-weight:700;color:#5B636E}' +
    '.nwc-r h3{margin:0 0 8px;font:700 15.5px/1.35 Roboto,sans-serif}.nwc-pr b{display:block;font-size:20px;font-weight:700}.nwc-pr small{font-size:12.5px;color:#5B636E}.nwc-who{display:block}.nwc-gh{padding:12px 18px;background:#FAFAFB;border-top:1px solid #E3E5E8;color:#2C2C2C;font-size:15px;line-height:1.4}.nwc-hd+.nwc-gh{border-top:0}.nwc-gh b{display:block;font-weight:700}.nwc-gh span{font-size:13.5px;color:#5B636E}.nwc-bed{margin:4px 0 0!important;font-size:15px;line-height:1.45;color:#2C2C2C}.nwc-bed b{font-weight:700}' +
    '.nwc-b,.nwc-more{min-height:44px;width:100%;border:1px solid #FF444F;border-radius:8px;background:#fff;color:#FF444F;font:500 14.5px/1.2 Roboto,sans-serif;cursor:pointer}.nwc-b:hover{background:#FFF1F2}' +
    '.nwc-more{margin:12px 0 0;border-color:#E3E5E8;color:#2C2C2C}.nwc-more:hover{color:#FF444F}.nwc-x{display:none}.nwc-all .nwc-x{display:grid}.nwc .nwc-n,.nwc-key .nwc-pn{margin:10px 0 0;font-size:12.5px;line-height:1.5;color:#5B636E}.nwc-key .nwc-pn{margin:-4px 0 2px}.nwc-key.nwv2-pick{padding:16px;gap:12px}.nwc-key>ul:empty{display:none}.nwc-key .nws-b{margin-top:0}' +
    '.nwc-ov{position:fixed;inset:0;z-index:2147483000;display:flex;align-items:center;justify-content:center;padding:16px;background:rgba(0,0,0,.45);font-family:Roboto,sans-serif;color:#2C2C2C}.nwc-d{position:relative;width:100%;max-width:720px;max-height:92vh;overflow:auto;padding:24px;border-radius:8px;background:#fff}' +
    '.nwc-d h2{margin:0 40px 4px 0;font:700 20px/1.3 Roboto,sans-serif}.nwc-d p{margin:0 0 14px;font-size:13.5px;line-height:1.5;color:#5B636E}.nwc-c{position:absolute;top:12px;right:12px;width:44px;height:44px;border:0;background:none;font-size:26px;cursor:pointer;color:#2C2C2C}' +
    '.nwc-f{display:grid;grid-template-columns:1fr 1fr;gap:14px;margin:0 0 14px}.nwc-f label{margin:0;min-width:0;font-size:13px;font-weight:600}.nwc-f .w{grid-column:1/-1}.nwc-f input,.nwc-f select,.nwc-f textarea{display:block;width:100%;height:46px;margin:6px 0 0;padding:0 12px;border:1px solid #E3E5E8;border-radius:8px;background:#fff;font:400 16px/1.3 Roboto,sans-serif;color:#2C2C2C}.nwc-f textarea{height:70px;padding:10px 12px}' +
    '.nwc-d .nwv2-go{width:100%}.nwc-d .nwc-e{margin:10px 0 0;color:#C62832;font-weight:500}.nwc-d a{color:#2C2C2C;font-weight:500}.nwc-pv{position:relative;z-index:5;padding:9px 16px;background:#2C2C2C;color:#fff;text-align:center;font:400 13px/1.4 Roboto,sans-serif}' +
    '.nwc-page .left-column .modal-more-div,.nwc-page .left-column .modal-filtertag-div,.nwc-page .left-column .div-block-77,.nwc-page .left-column .buttons-wrapper,.nwc-page .nwp-bar,.nwc-page .nwv2-hrs,.nwc-page .nwv2-hrs-card,.nwc-page .nwv2-work,.nwc-page .cafe-coworking-wrapper,.nwc-page .google-rating-wrapper{display:none !important}' +
    '.nwc-d,.nwc-d *{box-sizing:border-box}.nwc-kind{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px;margin:0 0 4px;font-size:15px;color:#2C2C2C}.nwc-kind span{display:inline-flex;align-items:center;gap:7px;padding:7px 12px;border-radius:8px;background:#FFF1F2;font-weight:500}.nwc-kind svg{flex:0 0 17px;width:17px;height:17px;color:#FF444F}.nwc-f label small{display:block;margin:6px 0 0;font-size:12.5px;font-weight:400;color:#5B636E}' +
    '.nwv2-stick .nwv2-claim{text-align:left!important;padding:0 19px;line-height:1.6}.nwv2-claim a:first-of-type::before{content:"\\A";white-space:pre}' +
    '.nwc-in1{display:flex;gap:16px}.nwc-tx{min-width:0}.nwc-ph{position:relative;flex:0 0 172px;height:129px;padding:0;border:0;border-radius:8px;overflow:hidden;background:#EEF0F2;cursor:pointer}.nwc-ph img{width:100%;height:100%;object-fit:cover;display:block}.nwc-ph i,.nwc-ct{position:absolute;right:8px;bottom:8px;padding:4px 8px;border-radius:8px;background:rgba(44,44,44,.88);color:#fff;font:500 12px/1.4 Roboto,sans-serif}.nwc-ph:hover i{background:#FF444F}' +
    '.nwc-g{max-width:1000px;padding:16px;display:grid;grid-template-columns:minmax(0,1fr) 290px;gap:24px}.nwc-big{position:relative;aspect-ratio:4/3;max-height:62vh;width:100%;border-radius:8px;overflow:hidden;background:#EEF0F2}.nwc-big img{width:100%;height:100%;object-fit:cover;display:block}.nwc-ct{right:12px;bottom:12px;font-size:13px}' +
    '.nwc-ar{position:absolute;top:50%;width:44px;height:44px;margin-top:-22px;padding:0;border:0;border-radius:8px;background:#fff;color:#2C2C2C;display:flex;align-items:center;justify-content:center;cursor:pointer}.nwc-ar svg{width:20px;height:20px}.nwc-ar:hover{color:#FF444F}.nwc-ar.nx{right:12px}.nwc-ar.pv{left:12px}' +
    '.nwc-th{display:grid;grid-template-columns:repeat(5,1fr);gap:8px;margin:8px 0 0}.nwc-th button{padding:0;border:2px solid transparent;border-radius:8px;overflow:hidden;background:#EEF0F2;aspect-ratio:4/3;cursor:pointer}.nwc-th button.on{border-color:#FF444F}.nwc-th img{width:100%;height:100%;object-fit:cover;display:block}' +
    '.nwc-gt{padding:36px 8px 8px 0}.nwc-gt h2{margin:0 0 14px}.nwc-gt ul{list-style:none;margin:0;padding:0}.nwc-gt li{display:flex;align-items:center;gap:10px;margin:0 0 9px;font-size:15px}.nwc-gt li svg{flex:0 0 17px;width:17px;height:17px;color:#FF444F}.nwc-gpr{margin:18px 0 14px;font-size:14px;color:#5B636E}.nwc-gpr b{font-size:26px;color:#2C2C2C}' +
    '@media (max-width:767px){.nwc-in1{display:block}.nwc-ph{display:block;width:calc(100% + 32px);height:auto;aspect-ratio:16/10;margin:-16px -16px 14px;border-radius:8px 8px 0 0}.nwc-g{display:block;padding:12px}.nwc-g .nwc-c{top:20px;right:20px;z-index:2;border-radius:8px;background:#fff;line-height:1}.nwc-big{max-height:none}.nwc-gt{padding:16px 4px 4px}.nwc-gt h2{margin:0 0 12px}.nwc-gpr{margin:14px 0 12px}}' +
    '.nwc-bar{display:none}@media (min-width:768px){#rooms.nwc{padding-top:28px}}@media (max-width:767px){.nwc h2{font-size:17px}.nwc ul.nwc-in{grid-template-columns:1fr}.nwc-t{border:0;border-radius:0;overflow:visible}.nwc-t .nwc-hd{display:none}.nwc-r{display:block;margin:0 0 12px;padding:16px;border:1px solid #E3E5E8 !important;border-radius:8px}.nwc-r>div{padding:0;border:0 !important}.nwc-all .nwc-x{display:block}.nwc-x{display:none}' +
    '.nwc-pr{margin:12px 0 0;padding:12px 14px 4px !important;border-radius:8px 8px 0 0;background:#F7F8FA}.nwc-pr b{display:inline;font-size:22px}.nwc-gh{margin:0 0 12px;padding:0;border:0;background:none;font-size:16px}.nwc-r+.nwc-gh{margin-top:24px}.nwc-who{display:inline}.nwc-who:before{content:", "}.nwc-bt{padding:8px 14px 14px !important;border-radius:0 0 8px 8px;background:#F7F8FA}.nwc-f{grid-template-columns:1fr}.nwc-d{padding:20px 16px}' +
    '.nwc-bar{position:fixed;left:0;right:0;bottom:0;z-index:1001;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px 16px calc(10px + env(safe-area-inset-bottom));background:#fff;border-top:1px solid #E3E5E8;font:400 13px/1.35 Roboto,sans-serif;color:#5B636E}.nwc-bar b{display:block;font-size:16px;color:#2C2C2C}.nwc-bar .nwv2-go{white-space:nowrap}body.nwc-page{padding-bottom:76px;--nw-chat-lift:66px}}' +
    '.nwc-kind .nwc-pm{background:#054a58;color:#fff}.nwc-kind .nwc-vf{padding:6px 11px;border:1px solid #054a58;background:#fff;color:#054a58}.nwc-kind .nwc-vf svg{color:#054a58}' +
    'body b.nwc-nop.nwc-nop.nwc-nop{font-size:14.5px;font-weight:400;line-height:1.45;color:#5B636E}' +
    '.nwc-of{margin:0;padding:12px 14px;border-radius:8px;background:#EEF4F5;font-size:14px;line-height:1.5;color:#2C2C2C}.nwc-of small{display:block;font-size:12.5px;color:#5B636E}.nwc-of b{display:block}' +
    '.nwc-key a.nwc-web{display:flex;align-items:center;justify-content:center;box-sizing:border-box;min-height:48px;margin:0;border:2px solid #054a58;border-radius:8px;background:#fff;color:#054a58;font:500 16px/1.2 Roboto,sans-serif;text-decoration:none}.nwc-key a.nwc-web:hover{background:#EEF4F5}' +
    '.nwc-so{display:flex;flex-wrap:wrap;justify-content:center;gap:4px 24px;margin:-6px 0}.nwc-so a{padding:10px 0;font-size:14.5px;font-weight:500;color:#2C2C2C;text-decoration:none}.nwc-so a:hover{color:#FF444F}.nwc-key .nwc-dn{margin:0;font-size:12.5px;line-height:1.5;color:#5B636E}' +
    '.nwc-al{margin:18px 0 0;padding:18px 0 0;border-top:1px solid #E3E5E8}.nwc-al h3{margin:0 0 12px;font:700 17px/1.35 Roboto,sans-serif}.nwc-als{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:12px}.nwc-als.n2{grid-template-columns:repeat(2,minmax(0,1fr))}.nwc-als.n1{grid-template-columns:minmax(0,340px)}' +
    '.nwc-alc{position:relative;display:block;margin:0;padding:0;border:1px solid #C9CED4;border-radius:8px;overflow:hidden;background:#fff;text-align:left;font:400 13.5px/1.45 Roboto,sans-serif;color:#5B636E;cursor:pointer}.nwc-alc:hover{border-color:#9AA1A9}.nwc-alc[aria-checked=true]{border-color:#FF444F;box-shadow:inset 0 0 0 1px #FF444F}.nwc-alc:disabled{cursor:default}' +
    '.nwc-alp{display:block;height:130px;background:#EEF0F2 center/cover no-repeat}.nwc-alt{display:block;padding:10px 12px 12px}.nwc-alt b{display:block;font-size:15px;line-height:1.3;color:#2C2C2C}.nwc-alt span{display:block}.nwc-alt .pr{margin-top:4px;font-size:15px;font-weight:700;color:#2C2C2C}.nwc-alt .st{margin-top:4px;font-weight:500;color:#2C2C2C}.nwc-alt .st.bad{color:#C62832}' +
    '.nwc-alb{position:absolute;top:10px;left:10px;width:26px;height:26px;border:1.5px solid #9AA1A9;border-radius:8px;background:#fff;display:flex;align-items:center;justify-content:center;color:#fff}.nwc-alb svg{width:17px;height:17px;opacity:0}.nwc-alc[aria-checked=true] .nwc-alb{background:#FF444F;border-color:#FF444F}.nwc-alc[aria-checked=true] .nwc-alb svg{opacity:1}' +
    '.nwc-alf{display:flex;align-items:center;gap:8px;margin:16px 0 0}.nwc-d .nwc-alf .nwv2-go{flex:1 1 auto;width:auto}.nwc-aln{min-height:48px;padding:8px 16px;border:0;border-radius:8px;background:none;color:#2C2C2C;font:500 15px/1.2 Roboto,sans-serif;cursor:pointer}.nwc-aln:hover{color:#FF444F}' +
    '@media (max-width:599px){.nwc-als,.nwc-als.n1,.nwc-als.n2{grid-template-columns:1fr}.nwc-alc{display:flex;align-items:stretch}.nwc-alp{flex:0 0 112px;align-self:stretch;height:auto;min-height:112px}.nwc-alt{min-width:0;flex:1 1 auto}.nwc-alf{position:sticky;bottom:-20px;margin:16px -16px -20px;padding:12px 16px;background:#fff;border-top:1px solid #E3E5E8}}' +
    '.nwc-mhd{display:flex;align-items:baseline;justify-content:space-between;gap:16px}.nwc-mhd a{flex:none;font:500 15px/1.4 Roboto,sans-serif;color:#2C2C2C;text-decoration:none;white-space:nowrap}.nwc-mhd a:hover,.nwc-mh .nwv2-card:hover b{color:#FF444F;text-decoration:none}' +
    '.listing-wrapper>.nwc-mh{flex:0 0 100%;width:100%;box-sizing:border-box;margin:28px 0 24px;padding:0 3px}@media (min-width:992px){.listing-wrapper>.nwc-mh .nwv2-near{grid-template-columns:repeat(4,minmax(0,1fr))}}@media (max-width:767px){.nwc-mhd i{display:none}}' +
    '.nwc-st{margin:0 40px 6px 0;font:500 13.5px/1.4 Roboto,sans-serif;color:#5B636E}.nwc-d h2:focus{outline:none}.nwc-s1>h2,.nwc-s2>h2{font-size:21px}.nwc-s1>p,.nwc-s2>p{margin-bottom:20px;font-size:14.5px}.nwc-d.nwc-s2{max-width:560px}.nwc-two{display:grid;grid-template-columns:1fr 1fr;gap:28px;margin:0 0 22px}.nwc-d [hidden]{display:none!important}' +
    '.nwc-two fieldset{min-width:0;margin:0;padding:0;border:0}.nwc-two legend{width:auto;margin:0 0 10px;padding:0;border:0;font:600 15px/1.3 Roboto,sans-serif;color:#2C2C2C}.nwc-two small{display:block;margin:10px 0 0;font-size:13px;line-height:1.45;color:#5B636E}.nwc-ch{display:grid;grid-template-columns:1fr 1fr;gap:10px}.nwc-ch label{position:relative;display:block;margin:0;min-width:0;cursor:pointer}.nwc-lg label:last-child:nth-child(odd){grid-column:1/-1}' +
    '.nwc-ch input{position:absolute;inset:0;width:100%;height:100%;margin:0;opacity:0;cursor:pointer}.nwc-ch span{display:flex;align-items:center;justify-content:center;min-height:46px;padding:4px 8px;border-radius:8px;box-shadow:inset 0 0 0 1px #D5D8DC;background:#fff;font:500 14.5px/1.25 Roboto,sans-serif;color:#2C2C2C;text-align:center}.nwc-ch label:hover span{box-shadow:inset 0 0 0 1px #FF444F}.nwc-ch input:checked+span{box-shadow:inset 0 0 0 2px #FF444F;background:#FFF1F2}.nwc-ch input:focus-visible+span{outline:2px solid #2C2C2C;outline-offset:2px}' +
    '.nwc-sum{display:flex;align-items:center;justify-content:space-between;gap:14px;margin:0 0 20px;padding:12px 14px;border-radius:8px;background:#F7F8FA;font-size:14.5px;line-height:1.45}.nwc-sum b{display:block;font-weight:500}.nwc-sum i{font-style:normal;color:#5B636E}.nwc-sum button,.nwc-addm{min-height:44px;padding:0;border:0;background:none;font:500 14.5px/1.3 Roboto,sans-serif;color:#2C2C2C;cursor:pointer}.nwc-sum button:hover,.nwc-addm:hover{color:#FF444F}.nwc-addm{display:block;margin:-6px 0 10px}.nwc-s2 .nwc-f{grid-template-columns:1fr;gap:16px}.nwc-s2 .nwc-f label{font-size:15px}.nwc-d .nwc-ft{margin:12px 0 0;text-align:center}' +
    '.nwc-ft a{text-decoration:none}@media (max-width:640px){.nwc-ch span{padding:4px 2px;font-size:14px}.nwc-two{grid-template-columns:1fr;gap:20px}.nwc-two fieldset:first-child .nwc-ch{grid-template-columns:repeat(3,1fr)}}' +
    '.nwc-own [data-cl=photos]>img,.nwc-own [data-cl=site]{display:none!important}';
  D.head.appendChild(st);
  D.body.classList.add('nwc-page', 'nwv2'); if (OWN) D.body.classList.add('nwc-own');
  ['.div-block-136', '.left-column'].forEach(function (s) { var e = q(s); if (e) e.classList.add('nwv2'); });

  if (A.preview) {
    var pv = D.createElement('div'); pv.className = 'nwc-pv';
    pv.textContent = 'Preview of ' + name + '. This page is not live, and requests do not send.';
    D.body.insertBefore(pv, D.body.firstChild);
    // The page underneath is another space's: its rating and hours go.
    all('.google-rating-wrapper,.left-column .div-block-77,.listings-5th-col .place_wrapper').forEach(function (e) { e.remove(); });
    var h1 = q('.div-block-136 h1') || q('h1'); if (h1) h1.textContent = name + (/coliving$/i.test(name) ? '' : ': Coliving') + ' in ' + (c.area && c.area !== c.city ? c.area + ', ' : '') + c.city;
    [0, 1500, 4000, 8000].forEach(function (ms) { setTimeout(function () { all('span.nwbc-c').forEach(function (e) { e.textContent = name; }); }, ms); });
    all('.gallery__component img.gallery__image, .image-div-mobile .w-slide img').forEach(function (im, i) {
      var P = c.photos || []; if (!P.length) return; im.removeAttribute('srcset'); im.removeAttribute('sizes'); im.src = P[i % P.length]; im.alt = name;
    });
    all('.map-div-main iframe,.map-div-mobile iframe').forEach(function (f) { f.src = 'https://www.google.com/maps?q=' + raw.lat + ',' + raw.lng + '&z=16&output=embed'; });
  }
  A.facts(raw);
  // Says what this is before anything else (Jonathan, 22 Dec 2026).
  var fx = q('.nwv2-facts');
  if (fx) {
    // Buildings of whole apartments, studios or lofts, not rooms in a house (Jonathan, 29 Dec 2026). Add a page's address ending here.
    var OWNP = { apartment: ['spain-madrid-be-casa-valdebebas', 'spain-madrid-be-casa-rivas', 'costa-rica-jaco-coconut-office', 'france-avignon-cowool-avignon', 'france-grenoble-cowool-grenoble', 'france-toulouse-cowool-toulouse', 'thailand-phuket-homa-phuket-town', 'colombia-medellin-kiin-living', 'colombia-bogota-plura-san-felipe', 'colombia-bogota-plura-nogal', 'colombia-bogota-plura-calle-81a', 'colombia-bogota-plura-santa-barbara', 'poland-warsaw-vonder-upriver', 'poland-warsaw-vonder-uptown', 'united-arab-emirates-dubai-hive-jvc'],
      studio: ['costa-rica-samara-locoworking', 'australia-sydney-uko-ultimo', 'australia-sydney-uko-kensington', 'australia-sydney-uko-surry-hills', 'australia-sydney-uko-surry-hills-village', 'australia-sydney-uko-paddington-village', 'australia-sydney-uko-glebe', 'australia-sydney-uko-alexandria', 'australia-melbourne-uko-melbourne-central', 'australia-sydney-uko-annandale', 'australia-sydney-uko-annandale-village', 'australia-sydney-uko-ashfield-village', 'australia-sydney-uko-balmain', 'australia-sydney-uko-newtown', 'australia-sydney-uko-potts-point', 'australia-sydney-uko-stanmore', 'australia-sydney-uko-west-ryde', 'australia-sydney-uko-mascot'],
      loft: ['mexico-guadalajara-mutuo-vive', 'netherlands-amsterdam-zoku-amsterdam', 'denmark-copenhagen-zoku-copenhagen', 'france-paris-zoku-paris', 'austria-vienna-zoku-vienna-coliving'] };
    var SL = location.pathname.replace(/\/+$/, '').split('/').pop(), FLAT = Object.keys(OWNP).filter(function (k) { return OWNP[k].indexOf(SL) >= 0; })[0];
    var kd = D.createElement('div'); kd.className = 'nwc-kind';
    kd.innerHTML = '<span>' + IC.bed + 'Coliving</span>' + (PM ? '<span class="nwc-pm">Premium</span><span class="nwc-vf">' + IC.ok + 'Verified by Nomadwise</span>' : '') + (c.partner ? '<span>' + IC.ok + 'Nomadwise partner</span>' : '') + (!DORM.length ? (FLAT ? 'Your own ' + FLAT + ', with shared spaces' : 'Your own room in a shared home') : OWNR.length ? 'Your own room, or a bed in a shared room' : 'A bed in a shared room');
    fx.insertBefore(kd, fx.firstChild);
  }
  A.photos(name);

  var U = { month: 0, '4 weeks': 1, week: 2, night: 3 }, un = function (r) { return U[r.per] || 0; };
  var priced = MAIN.filter(function (r) { return r.price != null; }).sort(function (a, b) { return un(a) - un(b) || a.price - b.price; });
  var from = priced.length ? 'From ' + cash(priced[0]) : 'Price on request', next = MAIN.filter(function (r) { return r.free_from && !r.full; })[0];
  var stay = c.min_stay ? 'Minimum stay ' + c.min_stay + (c.min_stay === 1 ? ' day' : ' days') : '';
  var fromPm = priced.length ? pm(priced[0]) : '';
  var bed = OWNR.length ? DORM.filter(function (r) { return r.price != null; }).sort(function (a, b) { return un(a) - un(b) || a.price - b.price; })[0] : null;
  // A home that caps utilities or adds one-off fees says so in its own words, in place of "bills included".
  var note = c.price_note || '', bills = note || !priced.length ? '' : ', bills included';
  var li = function (k, t) { return t ? '<li>' + IC[k] + '<span>' + esc(t) + '</span></li>' : ''; };
  var out = function (k, u, t, cls) { return /^https:\/\/|^http:\/\//i.test(u || '') ? '<a' + (cls ? ' class="' + cls + '"' : '') + ' href="' + esc(u) + '" data-out="' + k + '" target="_blank" rel="nofollow noopener">' + t + '</a>' : ''; };
  var pick = D.createElement('section');
  pick.className = 'nwv2-pick nwc-key'; pick.id = 'nwv2-pick'; pick.setAttribute('aria-label', 'Ask about a room');
  pick.innerHTML = '<div class="nwv2-pr"><b' + (priced.length ? '' : NOP) + '>' + esc(from) + '</b>' + fromPm + bills + '</div>' + (bed ? '<p class="nwc-bed">Bed in a shared room from <b>' + esc(cash(bed)) + '</b>' + pm(bed) + '</p>' : '') + (note ? '<p class="nwc-n nwc-pn">' + esc(note) + '</p>' : '') + '<ul>' + li('clock', stay) +
    li('cal', next ? (next.free_from <= iso ? 'A room is available now' : 'Next room free ' + day(next.free_from)) : '') + li('bed', c.bedrooms ? c.bedrooms + ' bedrooms in the home' : '') +
    '</ul>' + (PM && OF ? '<div class="nwc-of"><small>Offer from ' + esc(name) + '</small><b>' + esc(OF.title) + '</b>' + (OF.text ? esc(OF.text) : '') + '</div>' : '') +
    '<button type="button" class="nwv2-go">Ask about a room</button>' + (PM ? out('site', c.site, 'Visit website', 'nwc-web') +
      (c.whatsapp || c.instagram ? '<div class="nwc-so">' + out('whatsapp', c.whatsapp ? 'https://wa.me/' + c.whatsapp : '', 'WhatsApp') + out('instagram', c.instagram, 'Instagram') + '</div>' : '') +
      (c.site ? '<p class="nwc-dn">Book directly with ' + esc(name) + '. Mention your Nomadwise reference when you do.</p>' : '') : '');
  host.insertBefore(pick, host.firstChild);
  pick.addEventListener('click', function (e) { var a = e.target.closest && e.target.closest('a[data-out]'); if (a) A.track('coliving_premium_tap', { slug: A.slug, to: a.getAttribute('data-out') }); });

  // Wix keeps the full photo; ask it for the size we show.
  var pic = function (u, w, h) { return /static\.wixstatic\.com\/media\/[^\/]+$/.test(u) ? u + '/v1/fill/w_' + w + ',h_' + h + ',q_85/room.jpg' : u; };
  var shots = function (r) { return Array.isArray(r.photos) ? r.photos : []; };
  var sec = D.createElement('section'); sec.className = 'nwc nwp'; sec.id = 'rooms';
  var facts = function (r) { return r.dorm ? li('bunk', r.beds ? r.beds + ' beds in the room' : '') + li('ppl', r.mix) : li('ppl', zz(r)); };
  var head = function (r, i) {
    if (!DORM.length || !OWNR.length || (i && R[i - 1].dorm === r.dorm)) return '';
    return '<div class="nwc-gh"><b>' + (r.dorm ? 'Shared rooms' : 'Private rooms') + '</b><span>' + (r.dorm ? 'Your own bed in a room with other residents' : 'The room is yours alone') + '</span></div>';
  };
  var rows = R.map(function (r, i) {
    return head(r, i) + '<div class="nwc-r' + (i > 4 && !r.dorm ? ' nwc-x' : '') + '"><div class="nwc-in1">' + (shots(r).length ? '<button type="button" class="nwc-ph" data-i="' + i + '" aria-label="See photos of ' + esc(r.name) + '"><img src="' + esc(pic(shots(r)[0], 688, 516)) + '" alt="' + esc(r.name) + ' at ' + esc(name) + '" loading="lazy" decoding="async"><i>' + shots(r).length + (shots(r).length === 1 ? ' photo' : ' photos') + '</i></button>' : '') + '<div class="nwc-tx"><h3>' + esc(r.name) + '</h3><ul>' + facts(r) + li('size', r.size ? Number(r.size) + ' m\u00b2' : '') + li('bath', r.bathroom) + li('cal', free(r)) +
      '</ul></div></div><div class="nwc-pr"><b' + (r.price == null ? NOP : '') + '>' + esc(cash(r)) + '</b> <small>' + pm(r).trim() + (who(r) ? '<span class="nwc-who">' + who(r) + '</span>' : '') + '</small></div><div class="nwc-bt"><button type="button" class="nwc-b" data-i="' + i + '" aria-label="Ask about ' + esc(r.name) + '">Ask</button></div></div>';
  }).join('');
  sec.innerHTML = (c.shared.length ? '<section class="nwc"><h2>Shared spaces</h2><div class="nwc-tags">' + c.shared.map(function (t) { return '<span>' + IC.ok + esc(t) + '</span>'; }).join('') +
    // What a guest would expect and not find (Jonathan, 31 Dec 2026, option B).
    (c.kitchen === 'none' || c.kitchen === 'own' ? '<span class="nwc-no">' + I('<path d="M6 12h12"/>') + (c.kitchen === 'own' ? 'No shared kitchen, you have your own' : 'No shared kitchen mentioned') + '</span>' : '') + '</div></section>' : '') +
    (OF && !PM ? '<section class="nwc"><h2>' + esc(OF.title) + '</h2>' + (OF.text ? '<p>' + esc(OF.text) + '</p>' : '') + '</section>' : '') +
    (c.about ? '<section class="nwc"><h2>About ' + esc(name) + '</h2><p>' + esc(c.about) + '</p>' + (c.stay_note ? '<p>' + esc(c.stay_note) + '</p>' : '') + '</section>' : '') +
    (c.included.length ? '<section class="nwc"><h2>Included in the rent</h2><ul class="nwc-in">' + c.included.map(function (t) { return li('ok', t); }).join('') + '</ul></section>' : '') +
    '<section class="nwc"><h2>Rooms and prices</h2><div class="nwc-t"><div class="nwc-r nwc-hd"><div>Room</div><div>Price</div><div></div></div>' + rows + '</div>' +
    (OWNR.length > 5 ? '<button type="button" class="nwc-more">Show all ' + R.length + ' rooms</button>' : '') +
    '<p class="nwc-n">Prices from ' + esc(c.source) + ', checked ' + day(c.checked_on) + '. ' + (note ? esc(note) : 'Bills included.') + '</p></section>';
  host.insertBefore(sec, pick.nextSibling);
  var more = q('.nwc-more', sec);
  if (more) more.addEventListener('click', function () { var on = sec.classList.toggle('nwc-all'); more.textContent = on ? 'Show fewer rooms' : 'Show all ' + R.length + ' rooms'; });
  sec.addEventListener('click', function (e) { var b = e.target.closest && e.target.closest('.nwc-b'); if (b) return open(b.getAttribute('data-i'), b); var g = e.target.closest && e.target.closest('.nwc-ph'); if (g) gallery(+g.getAttribute('data-i'), g); });
  q('.nwv2-go', pick).addEventListener('click', function () { open('', this); });
  A.V2.go = function () { open('', null); };
  var bar = D.createElement('div'); bar.className = 'nwc-bar';
  bar.innerHTML = '<div><b' + (priced.length ? '' : NOP) + '>' + esc(from) + '</b>' + fromPm.trim() + bills + '</div><button type="button" class="nwv2-go">Ask about a room</button>';
  D.body.appendChild(bar); q('button', bar).addEventListener('click', function () { open('', this); });

  [function () { A.steps(name); }, PM ? function () {} : A.nearby, A.claim, A.mapSoon, A.wide, function () { if (A.twin) A.twin('work', c.work); }, moreHomes].forEach(function (f) { try { f(); } catch (e) {} });
  // More homes at the foot of the page (Jonathan, 29 Dec 2026, option A): up
  // to four, chosen by coliving_more (migration 472), which also has the off
  // switch. Never on a Premium page. Above Places to work nearby on a
  // computer, straight after How a request works on a phone.
  function moreHomes() {
    if (PM || !A.api) return;
    fetch(A.api + '/rest/v1/rpc/coliving_more', { method: 'POST', headers: { apikey: A.key, Authorization: 'Bearer ' + A.key, 'Content-Type': 'application/json' }, body: JSON.stringify({ p_slug: A.slug }) })
      .then(function (r) { return r.ok ? r.json() : null; }).then(function (d) {
        if (!d || !Array.isArray(d.homes) || d.homes.length < 2 || q('.nwc-mh')) return;
        // (places English puts 'the' before: the list in coliving-dir.js)
        var the = function (n) { return /^(Azores|Algarve|Pyrenees|French Alps|United States|United Kingdom|Philippines|Netherlands|Canary Islands|Dominican Republic|Czech Republic|Maldives|Dolomites|Alps|Gothic Quarter)$/.test(n || '') ? 'the ' + n : n; };
        var title = d.kind === 'in' ? 'More homes in ' + the(d.place) : d.kind === 'near' ? 'More homes in and around ' + the(d.place) : d.kind === 'country' ? 'More homes in ' + the(d.country) : 'More coliving homes', to = d.all;
        var m = D.createElement('section'); m.className = 'nwv2-sec nwc-mh'; m.setAttribute('aria-label', title);
        m.innerHTML = '<div class="nwc-mhd"><h2>' + esc(title) + '</h2><a href="/coliving' + (to ? '/' + esc(to.s) : '') + '" data-all="1">See all' + (to ? ' ' + to.x + '<i style="font-style:normal"> in ' + esc(the(to.n)) + '</i>' : '') + '</a></div><div class="nwv2-near">' + d.homes.map(function (h, i) {
          var pr = { price: h.p, currency: h.c, per: h.u };
          return '<a class="nwv2-card" href="/coliving/' + esc(h.s) + '" data-s="' + esc(h.s) + '" data-i="' + (i + 1) + '"><div class="nwv2-pic" aria-hidden="true" data-ph="' + esc(pic(String(h.ph).replace(/\/fit\/w_\d+,h_\d+/, '/fit/w_800,h_600'), 640, 480)) + '"></div><div class="nwv2-tx"><b>' + esc(h.n) + '</b>' +
            '<span class="nwv2-rate"><i aria-hidden="true">\u2605</i> ' + esc(String(h.r)) + (h.v ? ' (' + esc(String(h.v)) + ')' : '') + ' on Google</span><span>' + esc(h.w) + (h.b ? ' \u00b7 ' + h.b + (h.b === 1 ? ' bedroom' : ' bedrooms') : '') + '</span><span class="nwv2-cp">' + (h.p == null ? 'Price on request' : 'From ' + esc(cash(pr)) + pm(pr)) + '</span></div></a>';
        }).join('') + '</div>';
        var wrap = q('.listing-wrapper'), mq = window.matchMedia('(min-width:992px)');
        // The page moves its own parts between the two layouts, so this
        // looks again whenever something beside it is added or moved.
        var put = function () {
          var near = q('.nwv2-nearby'), how = q('.nwv2-how', host);
          if (mq.matches && wrap && D.body.classList.contains('nwv2-wide')) {
            if (near && near.parentNode === wrap) { if (m.nextElementSibling !== near) wrap.insertBefore(m, near); }
            else if (m.parentNode !== wrap || m.nextElementSibling) wrap.appendChild(m);
          } else if (how) { if (how.nextElementSibling !== m) how.parentNode.insertBefore(m, how.nextSibling); }
          else if (m.parentNode !== host) host.appendChild(m);
        };
        put();
        if (window.MutationObserver) { var mo = new MutationObserver(put); mo.observe(host, { childList: true }); if (wrap) mo.observe(wrap, { childList: true }); }
        if (mq.addEventListener) mq.addEventListener('change', function () { setTimeout(put, 0); });
        m.addEventListener('click', function (e) {
          var a = e.target.closest && e.target.closest('a'); if (!a) return;
          if (a.hasAttribute('data-all')) A.track('coliving_more_all', { slug: A.slug, to: to ? to.s : 'all' });
          else A.track('coliving_more_click', { slug: A.slug, to: a.getAttribute('data-s'), position: +a.getAttribute('data-i'), kind: d.kind });
        });
        var load = function () { [].forEach.call(m.querySelectorAll('[data-ph]'), function (x) { x.style.backgroundImage = 'url("' + x.getAttribute('data-ph').replace(/"/g, '%22') + '")'; x.removeAttribute('data-ph'); }); };
        if (!window.IntersectionObserver) return load();
        var io = new IntersectionObserver(function (es) { if (es.some(function (x) { return x.isIntersecting; })) { io.disconnect(); load(); } }, { rootMargin: '600px 0px' }); io.observe(m);
        var seen = new IntersectionObserver(function (es) { if (es.some(function (x) { return x.isIntersecting; })) { seen.disconnect(); A.track('coliving_more_seen', { slug: A.slug, kind: d.kind }); } }, { threshold: 0.4 }); seen.observe(m);
      }).catch(function () {});
  }
  // The partner banners: the same ones, in the same order, as the nearest
  // cafe or coworking page in the same country, read from that page.
  if (OWN && side && c.near && !PM) fetch('/coworking/' + c.near).then(function (r) { return r.ok ? r.text() : ''; }).then(function (t) {
    var b = t && new DOMParser().parseFromString(t, 'text/html').querySelector('.listings-5th-col .w-dyn-list[data-advert-slot]:not(.is-hidden)');
    if (!b) return;
    b = D.importNode(b, true);
    var big = window.matchMedia && matchMedia('(min-width:992px)').matches;
    var wide = function (host, cls, src, alt) {
      var im = b.querySelector('.w-dyn-item a[href*="' + host + '"] img'); if (!im) return;
      im.closest('.w-dyn-item').classList.add(cls); im.removeAttribute('srcset'); im.removeAttribute('sizes'); im.src = src; if (alt) im.alt = alt;
      if (host === 'ubigi') D.body.classList.add('nw-ubigi');
    };
    wide('ubigi', 'nwv2-ubwide', 'https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f236/6b23d0ab0090032126fb316c_Ubigi_summer_740x420.png', 'Ubigi: one eSIM for 200+ destinations');
    if (big) wide('safetywing.com', 'nwv2-widead', 'https://cdn.prod.website-files.com/64b6780f84d27e4bfd91f2d6/6b082a12e4cbe2034361b684_0002-1992240321205237671.jpeg');
    side.appendChild(b);
  }).catch(function () {});
  setTimeout(function () { D.body.classList.add('nwv2-chat'); }, 30000);
  A.track('coliving_view', { slug: A.slug, preview: A.preview, rooms: R.length, premium: PM });

  // One room's photos, large, with its facts and the button beside them.
  function gallery(i, btn) {
    if (q('.nwc-ov')) return;
    var r = R[i], P = shots(r), n = 0, o = D.createElement('div'), x0 = null; o.className = 'nwc-ov';
    var arrow = function (d) { return '<button type="button" class="nwc-ar ' + (d > 0 ? 'nx' : 'pv') + '" aria-label="' + (d > 0 ? 'Next' : 'Previous') + ' photo"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="' + (d > 0 ? 'M9 5l7 7-7 7' : 'M15 5l-7 7 7 7') + '"/></svg></button>'; };
    o.innerHTML = '<div class="nwc-d nwc-g" role="dialog" aria-modal="true" aria-label="Photos of ' + esc(r.name) + '"><button type="button" class="nwc-c" aria-label="Close">\u00d7</button><div class="nwc-gp"><div class="nwc-big"><img alt=""><span class="nwc-ct"></span>' + (P.length > 1 ? arrow(-1) + arrow(1) : '') + '</div>' +
      (P.length > 1 ? '<div class="nwc-th">' + P.map(function (u, k) { return '<button type="button" data-k="' + k + '" aria-label="Photo ' + (k + 1) + '"><img src="' + esc(pic(u, 240, 180)) + '" alt=""></button>'; }).join('') + '</div>' : '') + '</div>' +
      '<div class="nwc-gt"><h2>' + esc(r.name) + '</h2><ul>' + facts(r) + li('size', r.size ? Number(r.size) + ' m\u00b2' : '') + li('bath', r.bathroom) + li('cal', free(r)) + li('clock', stay) + '</ul><div class="nwc-gpr"><b' + (r.price == null ? NOP : '') + '>' + esc(cash(r)) + '</b>' + pm(r) + (who(r) ? ', ' + who(r) : '') + (r.price == null ? '' : bills) + '</div><button type="button" class="nwv2-go">Ask about this room</button></div></div>';
    D.body.appendChild(o);
    var big = q('.nwc-big img', o), th = [].slice.call(o.querySelectorAll('.nwc-th button'));
    var show = function (k) {
      n = (k + P.length) % P.length;
      big.src = pic(P[n], 1280, 960); big.alt = r.name + ', photo ' + (n + 1);
      q('.nwc-ct', o).textContent = (n + 1) + ' of ' + P.length;
      th.forEach(function (b, z) { b.classList.toggle('on', z === n); });
    };
    var shut = function () { D.removeEventListener('keydown', key); o.remove(); if (btn && btn.focus) btn.focus(); };
    var key = function (e) {
      if (e.key === 'Escape') shut();
      if (e.key === 'ArrowRight') show(n + 1);
      if (e.key === 'ArrowLeft') show(n - 1);
      if (e.key === 'Tab') { var t = [].slice.call(o.querySelectorAll('button')), a = D.activeElement; if (e.shiftKey && a === t[0]) { e.preventDefault(); t[t.length - 1].focus(); } else if (!e.shiftKey && a === t[t.length - 1]) { e.preventDefault(); t[0].focus(); } }
    };
    D.addEventListener('keydown', key);
    o.addEventListener('mousedown', function (e) { if (e.target === o) shut(); });
    o.addEventListener('click', function (e) {
      var b = e.target.closest('button'); if (!b) return;
      if (b.classList.contains('nwc-c')) shut();
      else if (b.classList.contains('nx')) show(n + 1);
      else if (b.classList.contains('pv')) show(n - 1);
      else if (b.hasAttribute('data-k')) show(+b.getAttribute('data-k'));
      else { shut(); open(String(i), btn); }
    });
    var area = q('.nwc-big', o);
    area.addEventListener('touchstart', function (e) { x0 = e.touches[0].clientX; }, { passive: true });
    area.addEventListener('touchend', function (e) { if (x0 === null) return; var d = e.changedTouches[0].clientX - x0; x0 = null; if (Math.abs(d) > 40) show(n + (d < 0 ? 1 : -1)); });
    show(0); q('.nwc-c', o).focus();
    A.track('coliving_photos_open', { slug: A.slug, room: r.name });
  }

  function open(i, btn) {
    if (q('.nwc-ov')) return;
    var o = D.createElement('div'), busy = false; o.className = 'nwc-ov';
    // Two short screens (Jonathan, 30 Dec 2026): when and how long with taps only, then a name and an email.
    var step = 1, sentIt = false, t00 = Date.now(), m0 = new Date(now.getFullYear(), now.getMonth() + (now.getDate() > 20 ? 1 : 0), 1);
    var FM = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    var mon = function (k) { var x = new Date(m0.getFullYear(), m0.getMonth() + k, 1); return { t: FM[x.getMonth()], v: FM[x.getMonth()] + ' ' + x.getFullYear() }; };
    var NS = 'Not sure yet', SH = 'A shorter stay first, if possible';
    var WHEN = [0, 1, 2, 3].map(mon).concat([{ t: 'Later', v: mon(4).v + ' or later' }, { t: NS, v: NS }]);
    var LONG = [].concat(c.week || (c.min_stay && c.min_stay <= 7) ? ['A week, to try it first'] : [], c.min_stay && c.min_stay >= 28 ? [] : ['Less than a month'], ['1 to 3 months', '3 to 6 months', 'More than 6 months', NS], c.min_stay && c.min_stay >= 28 ? [SH] : []).map(function (t) { return { t: t.replace('More than', 'Over'), v: t }; });
    var chips = function (n, l) { return '<div class="nwc-ch">' + l.map(function (x) { return '<label><input type="radio" name="' + n + '" value="' + esc(x.v) + '"><span>' + esc(x.t) + '</span></label>'; }).join('') + '</div>'; };
    var room = i === '' || i == null ? null : R[i];
    o.innerHTML = '<div class="nwc-d nwc-s1" role="dialog" aria-modal="true" aria-label="Ask about a room"><button type="button" class="nwc-c" aria-label="Close">\u00d7</button><div class="nwc-st">1 of 2</div><h2 tabindex="-1">When would you like to stay?</h2><p>A rough idea is fine. ' + esc(name) + ' will reply to you by email.</p>' +
      '<form novalidate><div class="nwc-a"><div class="nwc-two"><fieldset><legend>Moving in</legend>' + chips('d', WHEN) + '</fieldset><fieldset class="nwc-lg"><legend>Staying for</legend>' + chips('l', LONG) + (stay ? '<small>' + esc(stay) + '</small>' : '') + '</fieldset></div></div>' +
      '<div class="nwc-b2" hidden><div class="nwc-sum"><span><b></b><i>' + esc(room ? room.name + (room.price == null ? '' : ', ' + cash(room) + pm(room)) : 'Any room') + '</i></span><button type="button">Change</button></div><div class="nwc-f"><label>Your name<input name="n" autocomplete="name"></label><label>Your email<input name="e" type="email" autocomplete="email"></label><label class="w" hidden>Your message<textarea name="m"></textarea></label></div><button type="button" class="nwc-addm">Add a message (optional)</button></div>' +
      '<button type="submit" class="nwv2-go">Next</button><p class="nwc-e" role="alert" hidden></p><p class="nwc-ft">Free, with no obligation</p></form></div>';
    D.body.appendChild(o);
    var f = q('form', o), err = q('.nwc-e', o), el = f.elements, dl = q('.nwc-d', o);
    el.n.value = S.name || ''; el.e.value = S.email || ''; q('h2', o).focus();
    var go = function (n) {
      step = n; say(''); dl.className = 'nwc-d nwc-s' + n; dl.scrollTop = 0;
      q('.nwc-a', o).hidden = n === 2; q('.nwc-b2', o).hidden = n === 1;
      q('.nwc-st', o).textContent = n + ' of 2'; q('h2', o).textContent = n === 1 ? 'When would you like to stay?' : 'Where should they reply?';
      q('.nwc-d>p', o).textContent = n === 1 ? 'A rough idea is fine. ' + name + ' will reply to you by email.' : name + ' will reply to you by email.';
      q('.nwv2-go', f).textContent = n === 1 ? 'Next' : 'Send request';
      q('.nwc-ft', o).innerHTML = 'Free, with no obligation' + (n === 1 ? '' : '. Nomadwise receives a copy of replies, so we can help if you don\'t hear back. By sending you agree to our <a href="/legal-information" target="_blank" rel="noopener">terms</a>.');
      if (n === 2) { var w = el.d.value, z = el.l.value; q('.nwc-sum b', o).textContent = w === NS && z === NS ? 'Dates not sure yet' : (w === NS ? 'Date not sure yet' : w) + ', ' + (z === NS ? 'length not sure yet' : z.charAt(0).toLowerCase() + z.slice(1)); }
      if (n === 2 && window.matchMedia && window.matchMedia('(hover: hover)').matches) el.n.focus(); else q('h2', o).focus();
    };
    q('.nwc-sum button', o).addEventListener('click', function () { if (!busy) go(1); });
    q('.nwc-addm', o).addEventListener('click', function () { this.hidden = true; el.m.parentNode.hidden = false; el.m.focus(); });
    A.track('coliving_ask_open', { slug: A.slug, room: room ? room.name : 'any' });
    var shut = function () { if (busy) return; if (!sentIt) A.track('coliving_ask_left', { slug: A.slug, step: step, secs: Math.round((Date.now() - t00) / 1000), picked: !!(el.d.value || el.l.value) }); D.removeEventListener('keydown', key); o.remove(); if (btn && btn.focus) btn.focus(); };
    var key = function (e) {
      if (e.key === 'Escape') shut();
      if (e.key === 'Tab') { var t = [].slice.call(o.querySelectorAll('button,input,select,textarea,a')).filter(function (x) { return x.offsetParent; }), a = D.activeElement; if (e.shiftKey && a === t[0]) { e.preventDefault(); t[t.length - 1].focus(); } else if (!e.shiftKey && a === t[t.length - 1]) { e.preventDefault(); t[0].focus(); } }
    };
    D.addEventListener('keydown', key);
    o.addEventListener('mousedown', function (e) { if (e.target === o) shut(); }); q('.nwc-c', o).addEventListener('click', shut);
    var say = function (t, x) { err.textContent = t; err.hidden = !t; if (x) x.focus(); };
    var done = function (t, p) { busy = false; sentIt = true; dl.className = 'nwc-d'; q('.nwc-st', o).remove(); q('h2', o).textContent = t; q('.nwc-d>p', o).textContent = p; f.remove(); q('.nwc-c', o).focus(); };
    if (SHOW) { SHOW = false; S.name = 'Test'; S.email = 'you@example.com'; done('Request sent', 'This is a preview. Nothing is sent from this screen.'); also(o, shut, null, mon(1).v, '1 to 3 months', '', true); return; }
    f.addEventListener('submit', function (e) {
      e.preventDefault(); if (busy) return; say('');
      if (step === 1) {
        if (!el.d.value) return say('Please choose a month, or \u201cNot sure yet\u201d.', el.d[0]);
        if (!el.l.value) return say('Please choose how long, or \u201cNot sure yet\u201d.', el.l[0]);
        A.track('coliving_ask_next', { slug: A.slug, when: el.d.value, stay: el.l.value }); return go(2);
      }
      S.name = el.n.value.trim(); S.email = el.e.value.trim(); S.news = false;
      if (!S.name) return say('Please add your name.', el.n);
      if (!A.emailOk(S.email)) return say("That email doesn't look quite right.", el.e);
      if (A.preview) return done('This is where the request would send', 'This is a preview, so nothing was sent to ' + name + ' or saved.');
      var r = room, form = D.getElementById('wf-form-Research-Form'), box = form && form.closest('.w-form'), sorry = 'Sorry, that did not send. Please email spaces@nomadwise.io.';
      if (!box) return say(sorry);
      var lf = OWN && form.querySelector('[name="Listing"]'); if (lf) lf.value = name;
      asked(A.slug); var want = { r: r, d: el.d.value, l: el.l.value, m: el.m.value.trim() };
      A.fillForm(form, window, ['Asking about: ' + (r ? r.name + (r.price == null ? '' : ' (' + cash(r) + pm(r) + ')') : 'Any room'), 'Starting: ' + el.d.value, 'Staying: ' + el.l.value].concat(want.m ? ['', want.m] : [], ['', '(Sent from the room list on the page.)']).join('\n'));
      var ef = OWN && form.querySelector('input[type="email"]'); if (ef) ef.value = S.email;
      if (form.checkValidity && !form.checkValidity()) return say('Please check your name and email address.', el.e);
      var ok = q('.w-form-done', box), bad = q('.w-form-fail', box), t0 = Date.now(), on = function (x) { return x && getComputedStyle(x).display !== 'none'; };
      if (ok) ok.style.display = 'none'; if (bad) bad.style.display = 'none'; form.style.display = '';
      busy = true; q('.nwv2-go', f).textContent = 'Sending';
      try { form.requestSubmit(form.querySelector('[type="submit"]') || undefined); } catch (x) { busy = false; return say(sorry); }
      (function wait() {
        if (on(ok)) { A.track('coliving_request_sent', { slug: A.slug, room: r ? r.name : 'any', stay: el.l.value, when: el.d.value, shorter_first: el.l.value === SH }); return done('Request sent', 'Thank you. We pass it on to ' + name + ', and they reply to you at ' + S.email + '. You will have a confirmation from us by email in a few minutes, and we check later that they have replied.'), also(o, shut, want.r, want.d, want.l, want.m, false); }
        if (on(bad) || Date.now() - t0 > 60000) { busy = false; q('.nwv2-go', f).textContent = 'Send request'; return say(sorry); }
        setTimeout(wait, 300);
      })();
    });
  }

  // ------- "Want to also send your request to these homes?" (28 Dec 2026)
  // Up to three homes in the same place, close in price, with a room free on
  // the guest's date (coliving_similar, migration 465). Nothing is ticked to
  // start with. Each one goes through that home's own page, so it is filed,
  // passed on and given its own reference like any other request, and no home
  // is told that others were asked. A Premium home's page offers none.
  function asked(s) {
    var l = []; try { l = JSON.parse(sessionStorage.getItem('nwc_asked') || '[]'); } catch (e) {}
    if (s && l.indexOf(s) < 0) { l.push(s); try { sessionStorage.setItem('nwc_asked', JSON.stringify(l)); } catch (e) {} }
    return l;
  }
  function also(o, shut, r, start, stayFor, words, demo) {
    if (PM || !A.api) return;
    var room = r || (priced.length ? priced[0] : null), dorm = r ? !!r.dorm : !OWNR.length;
    var max = { 'A week, to try it first': 7, 'Less than a month': 31, '1 to 3 months': 92, '3 to 6 months': 183, 'A shorter stay first, if possible': 31 }[stayFor] || null;
    // the last day of the month they chose: a room that comes free during it still counts
    var pm2 = /^([A-Z][a-z]+) (\d{4})/.exec(start || ''), mi = pm2 ? 'JanFebMarAprMayJunJulAugSepOctNovDec'.indexOf(pm2[1].slice(0, 3)) / 3 : -1, by = mi >= 0 ? new Date(Date.UTC(+pm2[2], mi + 1, 0)).toISOString().slice(0, 10) : null;
    fetch(A.api + '/rest/v1/rpc/coliving_similar', { method: 'POST', headers: { apikey: A.key, Authorization: 'Bearer ' + A.key, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_slug: A.slug, p_start: by, p_max_days: max, p_price: room && room.price != null ? room.price : null, p_currency: room ? room.currency : null, p_per: room ? room.per : null, p_dorm: dorm }) })
      .then(function (x) { return x.ok ? x.json() : []; }).then(function (l) {
        var been = asked(), L = (Array.isArray(l) ? l : []).filter(function (h) { return h && h.s && h.n && been.indexOf(h.s) < 0; }).slice(0, 3);
        if (!L.length || !D.body.contains(o)) return;
        var on = {}, st = {}, did = 0, busy = false, box = D.createElement('div'); box.className = 'nwc-al'; q('.nwc-d', o).appendChild(box);
        var text = ['Asking about: ' + (dorm ? 'A bed in a shared room' : r ? 'A private room' : 'Any room'), 'Starting: ' + start, 'Staying: ' + stayFor].concat(words ? ['', words] : [], ['', '(Sent from the room list on the page.)']).join('\n');
        var draw = function (key) {
          var n = L.filter(function (h) { return on[h.s]; }).length;
          box.innerHTML = '<h3 id="nwc-alh" role="status">' + (did && !busy ? 'Sent to ' + did + ' more ' + (did === 1 ? 'home' : 'homes') + '. Each one replies to you by email.' : 'Want to also send your request to these homes?') + '</h3><div class="nwc-als n' + L.length + '" role="group" aria-labelledby="nwc-alh">' + L.map(function (h) {
            var s = st[h.s], R1 = { price: h.p, currency: h.c, per: h.u };
            return '<button type="button" class="nwc-alc" role="checkbox" data-s="' + esc(h.s) + '" aria-checked="' + !!(on[h.s] || s === 'sent') + '"' + (s || busy ? ' disabled' : '') + '><span class="nwc-alp"' + (h.ph ? ' style="background-image:url(&quot;' + esc(h.ph) + '&quot;)"' : '') + '></span><span class="nwc-alb" aria-hidden="true">' + IC.ok + '</span><span class="nwc-alt"><b>' + esc(h.n) + '</b>' +
              '<span>' + esc([h.l && h.l !== c.city ? h.l : c.city, h.b ? h.b + ' bedrooms' : ''].filter(Boolean).join(', ')) + '</span>' + (h.r ? '<span>\u2605 ' + esc(String(h.r)) + (h.v ? ' (' + esc(String(h.v)) + ')' : '') + ' on Google</span>' : '') +
              (h.f ? '<span>Free from ' + esc(day(h.f)) + '</span>' : '') + '<span class="pr">' + (h.p == null ? 'Price on request' : (dorm ? 'Bed at ' : 'Room at ') + esc(cash(R1)) + pm(R1)) + '</span>' +
              (s ? '<span class="st' + (s === 'fail' ? ' bad' : '') + '">' + (s === 'sent' ? 'Sent' : s === 'fail' ? 'Not sent. Open their page to ask them.' : 'Sending') + '</span>' : '') + '</span></button>';
          }).join('') + '</div><div class="nwc-alf">' + (busy ? '<button type="button" class="nwv2-go" disabled>Sending</button>' : n ? '<button type="button" class="nwv2-go" data-go="1">Send to ' + n + (n === 1 ? ' home' : ' homes') + '</button><button type="button" class="nwc-aln">No thanks</button>' : '<button type="button" class="nwv2-go" data-done="1">Done</button>') + '</div>';
          var k = key && q(key, box); if (k) k.focus();
        };
        box.addEventListener('click', function (e) {
          var b = e.target.closest('button'), s = b && b.getAttribute('data-s'); if (!b || busy) return;
          if (s) { on[s] = !on[s]; A.track('coliving_also_tick', { slug: A.slug, to: s, on: !!on[s] }); return draw('[data-s="' + s + '"]'); }
          if (!b.hasAttribute('data-go')) return shut();
          var todo = L.filter(function (h) { return on[h.s]; }), i = 0; busy = true;
          if (!demo) A.track('coliving_also_pressed', { slug: A.slug, homes: todo.length });
          (function next() {
            if (i >= todo.length) { busy = false; return draw('[data-done]'); }
            var h = todo[i++]; on[h.s] = false; st[h.s] = 'sending'; draw();
            var end = function (ok) { st[h.s] = ok ? 'sent' : 'fail'; if (ok) { did++; if (!demo) asked(h.s); } if (!demo) A.track('coliving_also_sent', { slug: A.slug, to: h.s, ok: ok }); next(); };
            if (demo) setTimeout(function () { end(true); }, 700); else sendOne(h, text, end);
          })();
        });
        draw(); if (!demo) A.track('coliving_also_shown', { slug: A.slug, homes: L.length });
      }).catch(function () {});
  }
  // One home: its own page, out of sight, its form filled and sent by
  // Webflow's own handler. Never tried twice, so nothing is sent twice.
  function sendOne(h, text, cb) {
    var fr = D.createElement('iframe'), over = false, t0 = Date.now();
    fr.setAttribute('aria-hidden', 'true'); fr.tabIndex = -1; fr.title = '';
    fr.style.cssText = 'position:absolute;left:-10000px;top:0;width:400px;height:600px;border:0;opacity:0;pointer-events:none';
    fr.src = '/coliving/' + h.s; D.body.appendChild(fr);
    // The page inside asks for the request to be filed a moment after sending.
    var end = function (ok) { if (over) return; over = true; setTimeout(function () { try { fr.remove(); } catch (e) {} }, ok ? 5000 : 0); cb(ok); };
    (function ready() {
      var form = null, W = null;
      try { var d = fr.contentDocument; W = fr.contentWindow; if (d && d.readyState === 'complete' && W && (W.Webflow || W.jQuery)) form = d.getElementById('wf-form-Research-Form'); } catch (e) { return end(false); }
      if (!form) return Date.now() - t0 < 25000 ? setTimeout(ready, 300) : end(false);
      var bx = form.closest('.w-form'), ok = bx && bx.querySelector('.w-form-done'), bad = bx && bx.querySelector('.w-form-fail'), lf = form.querySelector('[name="Listing"]');
      if (!ok || !lf) return end(false);
      try {
        lf.value = h.n; A.fillForm(form, W, text); var ef = form.querySelector('input[type="email"]'); if (ef) ef.value = S.email;
        if (form.checkValidity && !form.checkValidity()) return end(false);
        form.requestSubmit(form.querySelector('[type="submit"]') || undefined);
      } catch (e) { return end(false); }
      var t1 = Date.now(), shown = function (x) { try { return x && W.getComputedStyle(x).display !== 'none'; } catch (e) { return false; } };
      (function wait() { if (shown(ok)) return end(true); if (shown(bad) || Date.now() - t1 > 45000) return end(false); setTimeout(wait, 300); })();
    })();
  }
  // Save this home (Jonathan, 30 Dec 2026, coliving-save.js). A Premium page
  // keeps the button and never shows the way to other homes.
  if (OWN) {
    var sv = D.createElement('script'); sv.src = 'https://nomadmaps.io/coliving-save.js'; sv.async = true;
    sv.onload = function () { if (window.nwSave) window.nwSave.button(q('.nwv2-go', pick), A.slug, name, PM); }; D.head.appendChild(sv);
    // "Ask about a room" in the saved homes comes here with #ask.
    var askNow = function () { if (location.hash !== '#ask') return; try { history.replaceState(null, '', location.pathname + location.search); } catch (e) {} if (!q('.nwc-ov')) open('', null); };
    window.addEventListener('hashchange', askNow); askNow();
  }
  // ?show=sent opens the Request sent screen without sending anything.
  if (SHOW) open('', null);
};
