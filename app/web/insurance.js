/* The new /insurance page (Jonathan, 18 Dec 2026): "i like it all" to
 * three mock-ups, built in this order:
 *   A. Guide me: three questions, then a starting-point box.
 *   B. Compare: providers side by side, Travelling / Living abroad.
 *   C. Where are you going: search over the country insurance guides.
 * then how we compare, how Nomadwise is paid, and a short FAQ.
 *
 * chat.js loads this file only on /insurance and only as a PREVIEW:
 * where the address had ?ins=1 (kept for that tab; ?ins=0 turns it off).
 * The old page is untouched for everyone else. To go live, change the
 * check in chat.js.
 *
 * Rules that must hold:
 *  - Every price and limit here was read from the provider on 18 Dec 2026
 *    (Genki from Genki's own price tool, the rest from each provider's own
 *    site). Where the provider does not state a figure, the cell says
 *    "See their site". Nothing is estimated and nothing is converted.
 *  - Provider links are READ FROM THE OLD CARDS on the page, so each link
 *    and its tag stays exactly as it is in Webflow. No link is built here.
 *  - It describes plans; it never tells a reader what to buy ("a starting
 *    point, not personal advice").
 *  - Genki and SafetyWing are "Our picks" (Jonathan, 18 Dec 2026).
 *  - Look: 8px corners, red #FF444F buttons, a chosen option is white
 *    with a thin red outline, pink #FFF1F2 boxes, no teal, no underlines.
 */
(function () {
  'use strict';
  if (window.__nwIns) return;
  window.__nwIns = true;
  var CHECKED = '18 Dec 2026';
  /* V2: Leonie's desktop redesign (18 Dec 2026), design only: same copy,
   * prices and links, new type scale, hero and order. LIVE for every visitor
   * (Jonathan, 18 Dec: "Can you set it live"). ?insv=1 shows the earlier
   * layout for that browser tab; ?insv=2 switches back. */
  var V2 = (function () {
    var q = /[?&]insv=([12])(?:&|$)/.exec(location.search), f = null;
    try { if (q) sessionStorage.setItem('nw_insv', q[1]); f = sessionStorage.getItem('nw_insv'); } catch (e) { f = q ? q[1] : null; }
    return f !== '1';
  })();
  /* The old picture banner is hidden as early as this file runs, so it is
   * not drawn for a moment before the new hero takes its place. A script in
   * the page head may already have done it under the same id. */
  (function () {
    try {
      var hp = document.getElementById('nwins-hp');
      if (!V2) { if (hp && hp.parentNode) hp.parentNode.removeChild(hp); return; }
      if (hp) return;
      hp = document.createElement('style'); hp.id = 'nwins-hp'; hp.textContent = '.header_section{display:none}';
      document.head.appendChild(hp);
    } catch (e) {}
  })();
  var SEE = '<span class="nwi-see">See their site</span>';
  var QUOTE = 'By quote<br><span class="nwi-sm">depends on age, trip and where you live</span>';

  function ph(ev, props) { try { if (window.posthog && window.posthog.capture) window.posthog.capture(ev, props || {}); } catch (e) {} }
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }

  // Provider links, read from the old cards so the tags stay exact.
  var KEYS = ['genki', 'safetywing', 'insurednomads', 'imgglobal', 'truetraveller', 'worldnomads'];
  var NAMES = { genki: 'Genki', safetywing: 'SafetyWing', insurednomads: 'Insured Nomads', imgglobal: 'IMG Global', truetraveller: 'True Traveller', worldnomads: 'World Nomads' };
  var LINK = {};
  function readLinks() {
    KEYS.forEach(function (k) {
      var a = document.querySelector('a[href*="utm_content=' + k + '-insurance-directory"]');
      if (!a) return;
      var h = a.getAttribute('href');
      /* A link saved as site.com/&utm_content=... (an & where the ? belongs)
       * lands on the provider's Not Found page: True Traveller's did, checked
       * 18 Dec 2026. Put the ? back; nothing else in the link is touched. */
      if (h.indexOf('?') < 0 && /^https?:\/\/[^\/]+\/&/.test(h)) h = h.replace('/&', '/?');
      LINK[k] = h;
    });
  }
  function go(k, label, from, cls) {
    if (!LINK[k]) return '';
    return '<a class="' + (cls || 'nwi-btn') + '" href="' + esc(LINK[k]) + '" target="_blank" rel="noopener sponsored" data-p="' + k + '" data-from="' + from + '">' + label + '</a>';
  }

  // ---- B. The comparison ------------------------------------------------
  var ROWS = ['Price', 'Overall limit', 'You pay first', 'How long', 'Home country', 'Keep in mind'];
  /* A price cell: the headline price, what it buys, then short rows (ages
   * or plan levels) lined up in two columns so they can be read at a glance
   * (Jonathan, 18 Dec: "these prices can be displayed much better"). */
  function price(head, unit, rows, ex, note) {
    var h = '<div class="nwi-ph">' + head + '</div><div class="nwi-pu">' + unit + '</div>';
    if (ex) h += '<div class="nwi-pe"><span>EXAMPLE</span>' + ex + '</div>';
    if (rows) h += '<div class="nwi-prs">' + rows.map(function (r) { return '<div><span>' + r[0] + '</span><b>' + r[1] + '</b></div>'; }).join('') + '</div>';
    if (note) h += '<div class="nwi-pnote">' + note + '</div>';
    return h;
  }
  var GP = ['From EUR 59.70', 'a month, by age'], SP = ['From US$62.72', 'every 4 weeks, by age'];
  var TRAVEL = [
    { k: 'genki', plan: 'Traveler', pick: 1, c: [
      price(GP[0], GP[1], [['18 to 29', 'EUR 59.70'], ['30 to 39', 'EUR 68.10'], ['40 to 49', 'EUR 89.40'], ['50 to 59', 'EUR 123.00'], ['60 to 69', 'EUR 198.30']]),
      /* Genki's Traveler conditions, read 21 Dec 2026: overall limit EUR 500,000
       * (was 1,000,000), and Mexico has its own EUR 250,000 limit plus limits
       * per hospital day and per surgery. */
      'EUR 500,000<br><span class="nwi-sm">EUR 250,000 in Mexico</span>',
      'EUR 50 per case, not for hospital stays',
      'Up to 12 months, cancel after the first month',
      'Emergencies only, within 6 weeks of arriving',
      'Dental only after an accident. You pay and claim back, except hospital stays. USA and Canada cost extra. In Mexico there are also limits per hospital day and per surgery.'] },
    { k: 'safetywing', plan: 'Essential', pick: 1, c: [
      price(SP[0], SP[1], [['10 to 39', 'US$62.72'], ['40 to 49', 'US$102.76'], ['50 to 59', 'US$161.28'], ['60 to 69', 'US$218.96']]),
      'US$250,000', 'No deductible',
      'Up to 364 days at a time',
      'Emergencies on visits home: 30 days in any 90<br><span class="nwi-sm">15 days if home is the USA</span>',
      'Covers new, unexpected illness and injury only.'] },
    /* off: Insured Nomads paused online sales (their site, 18 Dec 2026: "We're
     * making some changes"). Jonathan: "hide column until back". To bring the
     * column back, delete `off: 1,` and put a price back in the first cell. */
    { k: 'insurednomads', off: 1, plan: 'World Explorer', c: [
      'Not on sale online right now<br><span class="nwi-sm">their site says new plans are coming. Read 18 Dec 2026</span>', 'Up to US$2,000,000', 'A deductible you choose', '7 to 364 days, one trip', SEE,
      'Their site is paused while they change plans, so you cannot get a price or buy online today. Enquiries go by email.'] },
    { k: 'imgglobal', plan: 'Patriot Lite', c: [
      price('US$41.08', 'for 31 days', null, 'Age 30, UK resident, Thailand. US$50,000 limit, no deductible.', 'Higher limits cost more.'), 'US$50,000 to US$1,000,000<br><span class="nwi-sm">up to US$8,000,000 on Platinum</span>', 'US$0 to US$2,500, your choice', 'Renewable up to 24 months', 'Short trips home, up to 14 days in a row',
      'Limits start at US$50,000, so check the one you choose.'] },
    { k: 'truetraveller', plan: 'Single Trip', c: [
      price('From &pound;80.81', 'for 31 days', [['True Value', '&pound;80.81'], ['Traveller', '&pound;100.99'], ['Traveller Plus', '&pound;120.01']], 'Age 30, UK resident, worldwide without USA and Canada.'), '&pound;10,000,000', '&pound;125, &pound;75 or &pound;35 per claim<br><span class="nwi-sm">True Value, Traveller, Traveller Plus</span>', 'One trip of any length, can be extended', 'No cover while at home<br><span class="nwi-sm">you can visit and resume the trip</span>',
      'Only for people who live in the UK or Europe. Bought while already away, the first 48 hours cover serious accidents only.'] },
    { k: 'worldnomads', plan: 'Standard, Explorer', c: [
      price('From &pound;148.33', 'for 31 days', [['Standard', '&pound;148.33'], ['Explorer', '&pound;155.75']], 'Age 30, UK resident, Thailand.'), '&pound;5,000,000 or &pound;10,000,000 for UK residents<br><span class="nwi-sm">US$150,000 on Explorer for US residents</span>', '&pound;100 per claim for UK residents', 'Up to 180 days for US residents, up to a year for UK residents', 'No cover while at home<br><span class="nwi-sm">UK residents can visit and resume the trip</span>',
      'Plans and limits change with your country of residence. UK residents must be 64 or younger.'] }
  ];
  var LONG = [
    { k: 'genki', plan: 'Native', pick: 1, c: [
      '<b>From EUR 135</b><br><span class="nwi-sm">a month at 18, rises with age</span>',
      'EUR 1,000,000 a year<br><span class="nwi-sm">EUR 3,500,000 on Premium</span>',
      'EUR 0, 500 or 1,000 a year, your choice',
      'Ongoing. New members up to age 55',
      'Basic: 182 days after you arrive. Premium: no extra limit',
      'Basic has no dental. Waiting periods of 3 to 12 months for dental, maternity, mental health and preventive care.'] },
    { k: 'safetywing', plan: 'Complete', pick: 1, c: [
      '<b>US$177.50</b><br><span class="nwi-sm">a month, ages 18 to 39</span>',
      'US$1,500,000',
      SEE,
      'Ongoing. Sign up until age 64',
      'No cover restrictions at home',
      'Does not cover pre-existing conditions.'] }
  ];
  function table(set) {
    var nm = set === LONG ? 'long' : 'travel';
    set = set.filter(function (p) { return !p.off; });
    var h = '<div class="nwi-tw"><table class="nwi-t" data-n="' + nm + '"><thead><tr><th class="nwi-r"></th>';
    set.forEach(function (p) {
      h += '<th' + (p.pick ? ' class="nwi-hi"' : '') + '>' + (p.pick ? '<span class="nwi-pick">OUR PICK</span>' : '') + esc(NAMES[p.k]) + '<small>' + esc(p.plan) + '</small></th>';
    });
    h += '</tr></thead><tbody>';
    ROWS.forEach(function (r, i) {
      h += '<tr><td class="nwi-r">' + r + '</td>';
      set.forEach(function (p) { h += '<td' + (p.pick ? ' class="nwi-hi"' : '') + '>' + p.c[i] + '</td>'; });
      h += '</tr>';
    });
    h += '<tr><td class="nwi-r"></td>';
    set.forEach(function (p) { h += '<td' + (p.pick ? ' class="nwi-hi"' : '') + '>' + go(p.k, 'See prices', 'table', V2 && !p.pick ? 'nwi-btn nwi-out' : 'nwi-btn') + '</td>'; });
    return h + '</tr></tbody></table></div>';
  }

  // ---- A. The three questions -------------------------------------------
  var Q = [
    { id: 'len', q: 'How long will you be away?', o: [['u3', 'Under 3 months'], ['u12', '3 to 12 months'], ['y1', 'A year or more'], ['open', 'No end date']] },
    { id: 'visa', q: 'Do you need it for a visa or residence permit?', o: [['yes', 'Yes'], ['no', 'No'], ['unsure', 'Not sure']] },
    { id: 'age', q: 'Your age', o: [['a', '18 to 29'], ['b', '30 to 39'], ['c', '40 to 49'], ['d', '50 to 59'], ['e', '60 or over']] }
  ];
  var ANS = {};
  var PR = {
    traveler: { a: ['EUR 59.70', 'a month, ages 18 to 29'], b: ['EUR 68.10', 'a month, ages 30 to 39'], c: ['EUR 89.40', 'a month, ages 40 to 49'], d: ['EUR 123.00', 'a month, ages 50 to 59'], e: ['EUR 198.30', 'a month, ages 60 to 69'] },
    /* SafetyWing's own pricing calculator, read 18 Dec 2026 (4-week billing, no add-ons). */
    essential: { a: ['US$62.72', 'every 4 weeks, ages 10 to 39'], b: ['US$62.72', 'every 4 weeks, ages 10 to 39'], c: ['US$102.76', 'every 4 weeks, ages 40 to 49'], d: ['US$161.28', 'every 4 weeks, ages 50 to 59'], e: ['US$218.96', 'every 4 weeks, ages 60 to 69'] },
    native: { a: ['From EUR 135', 'a month, Basic, rises with age'], b: ['From EUR 165', 'a month, Basic, rises with age'], c: ['From EUR 210', 'a month, Basic, rises with age'], d: ['From EUR 324', 'a month at 50, Basic. New members up to 55'], e: ['Not open at 60 or over', 'new members up to age 55'] },
    complete: { a: ['US$177.50', 'a month, ages 18 to 39'], b: ['US$177.50', 'a month, ages 18 to 39'], c: ['US$253.50', 'a month, ages 40 to 49'], d: ['US$380.50', 'a month, ages 50 to 59'], e: ['US$681.50', 'a month, ages 60 and over. Sign up until 64'] }
  };
  function plan(k, name, kind, pr, facts, guide) {
    var p = pr || ['See the price for your age', ''];
    return '<div class="nwi-plan"><div class="nwi-pn">' + name + '</div><div class="nwi-pt">' + kind + '</div>' +
      '<div class="nwi-pp">' + p[0] + (p[1] ? ' <small>' + p[1] + '</small>' : '') + '</div><ul>' +
      facts.map(function (f) { return '<li>' + f + '</li>'; }).join('') + '</ul>' +
      go(k, 'See ' + name, 'picker') + '<a class="nwi-btn2" href="' + guide + '">Read our ' + NAMES[k] + ' guide</a></div>';
  }
  /* Genki's own price calculator, opened on request under the result.
   * LIVE for every visitor (Jonathan, 21 Dec 2026: "do all three"); before
   * that it was a preview behind ?gw=1. ?gw=0 turns it off for that tab. To
   * go back to preview only, change `f !== '0'` to `f === '1'` below. It is
   * loaded only when the reader opens it, set to the age they picked. Genki's widget puts its
   * own label on its links, so with=nomadwise is what credits the sale. */
  var GW = (function () {
    var q = /[?&]gw=([01])(?:&|$)/.exec(location.search), f = null;
    try { if (q) sessionStorage.setItem('nw_gw', q[1]); f = sessionStorage.getItem('nw_gw'); } catch (e) { f = q ? q[1] : null; }
    return f !== '0';
  })();
  var GW_AGE = { a: '0-29', b: '30-39', c: '40-49', d: '50-59', e: '60-69' };
  function calc(long, a) {
    if (!GW || (long && a === 'e')) return '';
    var src = 'https://widgets.genki.world/calculator?with=nomadwise&theme=light&product=' + (long ? 'native' : 'traveler') +
      (long ? '' : '&traveler.age-group=' + GW_AGE[a]) + '&utm_content=insurance-directory-widget';
    return '<div class="nwi-gw"><button type="button" class="nwi-btn2 nwi-gwb" data-src="' + src + '" aria-expanded="false">Open Genki\'s price calculator</button><div class="nwi-gwf" hidden></div></div>';
  }
  function result() {
    if (!ANS.len || !ANS.visa || !ANS.age) return '';
    var long = ANS.len === 'y1' || ANS.len === 'open' || ANS.visa === 'yes';
    var a = ANS.age, h = '<div class="nwi-res"><div class="nwi-k">A STARTING POINT FOR YOU</div>';
    if (long) {
      h += '<h2>International health insurance</h2><p>Ongoing cover that includes routine care, for people settling abroad or staying a year or more.</p><div class="nwi-plans">' +
        plan('genki', 'Genki Native', 'International health insurance', PR.native[a], ['Up to EUR 1,000,000 a year on Basic, EUR 3,500,000 on Premium', 'Choose EUR 0, 500 or 1,000 to pay first each year', 'New members up to age 55'], '/blog/genki-insurance-review') +
        plan('safetywing', 'SafetyWing Complete', 'Nomad Insurance, full health cover', PR.complete[a], ['US$1,500,000 overall limit', 'No cover restrictions in your home country', 'Sign up until age 64, then renew for as long as you like'], '/blog/safetywing-insurance-essential-complete') + '</div>';
      if (ANS.visa === 'yes') h += '<div class="nwi-note"><b>For a visa or permit:</b> each authority decides what it accepts, and no insurer can promise acceptance. Check the rules for your permit first. Our country guides say what each one asks for.</div>';
    } else {
      h += '<h2>Travel medical insurance</h2><p>Cover for new illness and injury while you move around, paid as you go and easy to stop.</p><div class="nwi-plans">' +
        plan('genki', 'Genki Traveler', 'Travel health insurance', PR.traveler[a], ['Up to EUR 500,000 cover, EUR 250,000 in Mexico', 'EUR 50 per case, not for hospital stays', 'Up to 12 months, cancel after the first month'], '/blog/genki-insurance-review') +
        plan('safetywing', 'SafetyWing Essential', 'Nomad Insurance, travel medical', PR.essential[a], ['Up to 364 days at a time', 'Up to 30 days of medical cover in your home country', 'Lost luggage, travel delays, emergency evacuation'], '/blog/safetywing-insurance-essential-complete') + '</div>';
      if (ANS.visa === 'unsure') h += '<div class="nwi-note"><b>Not sure about a visa?</b> Many permits ask for full health insurance, not travel insurance. Find your country below to see what it asks for.</div>';
    }
    if (long && a === 'd') h += '<div class="nwi-note">Genki Native takes new members up to age 55 and SafetyWing Complete up to 64.</div>';
    if (long && a === 'e') h += '<div class="nwi-note">Genki Native takes new members up to age 55, so it is not open to join at 60 or over. SafetyWing Complete takes new members up to 64.</div>';
    if (!long && a === 'e') h += '<div class="nwi-note">Both plans take travellers up to age 69.</div>';
    h += calc(long, a);
    h += '<div class="nwi-fine">This is a starting point, not personal advice. Prices read on ' + CHECKED + '. Check the policy wording before you buy. <a href="/blog/travel-insurance-vs-digital-nomad-insurance">Travel insurance or nomad insurance: which one do I need?</a></div></div>';
    return h;
  }
  function picker() {
    var h = V2 ? '<h2>Find the right kind of cover in 3 questions</h2><div class="nwi-panel">' : '<div class="nwi-panel"><h2>Find the right kind of cover in 3 questions</h2>';
    Q.forEach(function (q, i) {
      h += '<div class="nwi-q"><h3>' + (i + 1) + '. ' + q.q + '</h3><div class="nwi-chips">';
      q.o.forEach(function (o) { h += '<button type="button" class="nwi-chip' + (ANS[q.id] === o[0] ? ' on' : '') + '" aria-pressed="' + (ANS[q.id] === o[0]) + '" data-q="' + q.id + '" data-v="' + o[0] + '">' + o[1] + '</button>'; });
      h += '</div></div>';
    });
    return h + '<div id="nwi-res">' + result() + '</div></div>';
  }

  // ---- C. Country guides (the insurance articles in the sitemap) ---------
  var CTY = 'albania antigua argentina australia bali barbados brazil canada chile colombia costa-rica croatia cyprus czech-republic dubai ecuador egypt estonia georgia germany greece hungary iceland india indonesia japan kenya malaysia malta mexico montenegro morocco netherlands new-zealand norway panama peru philippines poland portugal romania serbia singapore south-korea spain sri-lanka taiwan thailand turkey uruguay vietnam'.split(' ');
  var POP = ['thailand', 'bali', 'dubai', 'germany', 'colombia', 'mexico', 'portugal', 'vietnam'];
  var MORE = [
    ['Already abroad?', 'Which plans let you sign up after you have left home.', '/blog/travel-insurance-already-abroad'],
    ['Travel or nomad insurance?', 'The difference, and which one fits your trip.', '/blog/travel-insurance-vs-digital-nomad-insurance'],
    ['Several countries in one trip', 'Cover that follows you across borders.', '/blog/best-multi-country-travel-insurance-digital-nomads'],
    ['On a budget', 'The lower-cost plans and what they leave out.', '/blog/best-budget-travel-insurance-digital-nomads'],
    ['Long term in South-East Asia', 'For stays of many months in the region.', '/blog/best-long-term-travel-insurance-southeast-asia'],
    ['Cover for your laptop', 'Which plans insure your work kit.', '/blog/best-digital-nomad-insurance-laptop-coverage']
  ];
  function cname(s) { return s.split('-').map(function (w) { return w.charAt(0).toUpperCase() + w.slice(1); }).join(' ').replace('Turkey', 'T\u00fcrkiye'); }
  function curl(s) { return '/blog/best-digital-nomad-insurance-' + s; }
  function countries() {
    var h = '<div class="nwi-pink"><h2>Where are you going?</h2><div class="nwi-search"><svg class="nwi-mag" viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><circle cx="11" cy="11" r="7" fill="none" stroke="currentColor" stroke-width="2"/><path d="M16.5 16.5L21 21" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg><input id="nwi-in" type="search" autocomplete="off" placeholder="Type a country, for example Thailand" aria-label="Find a country insurance guide" role="combobox" aria-expanded="false" aria-controls="nwi-dd"><div id="nwi-dd" class="nwi-dd" role="listbox" hidden></div></div><div class="nwi-pop">POPULAR</div><div class="nwi-chips">';
    POP.forEach(function (s) { h += '<a class="nwi-chip" href="' + curl(s) + '" data-c="' + s + '">' + cname(s) + '</a>'; });
    h += '</div><details class="nwi-all"><summary>All ' + CTY.length + ' country guides</summary><div class="nwi-chips">';
    CTY.forEach(function (s) { h += '<a class="nwi-chip" href="' + curl(s) + '" data-c="' + s + '">' + cname(s) + '</a>'; });
    return h + '</div></details></div>';
  }

  var FAQ = [
    ['Can I buy insurance after I have already left home?', 'Often, yes. SafetyWing says Essential can be bought before you leave or after you have left. World Nomads says you can buy while travelling. True Traveller also sells to people already travelling, with no medical cover for the first 48 hours except a serious accident. <a href="/blog/travel-insurance-already-abroad">Read the already abroad guide.</a>'],
    ['Will this be accepted for a visa or residence permit?', 'It depends on the permit. Each authority decides, and insurers say they cannot promise acceptance. Many permits ask for full health insurance for the whole stay, not travel insurance. Our country guides set out what each one asks for.'],
    ['What is the difference between travel medical and health insurance?', 'Travel medical insurance covers new illness and injury while you are on the move, usually for up to a year at a time. International health insurance is ongoing and adds routine care, with waiting periods for some treatments. <a href="/blog/travel-insurance-vs-digital-nomad-insurance">Read the full comparison.</a>'],
    ['Why do the prices here differ from the price I am quoted?', 'Prices rise with age and change with where you travel, above all for the USA. The figures here were read from each provider on ' + CHECKED + ' for the ages shown. The provider\'s own quote is the one that counts.']
  ];

  var CSS = [
    '#nwins{font-family:Roboto,"Helvetica Neue",Arial,sans-serif;color:#2C2C2C;text-align:left;width:min(1152px,calc(100vw - 32px));position:relative;left:50%;transform:translateX(calc(-50% - var(--nwi-sb,0px) / 2));margin:8px 0 56px;line-height:1.45;box-sizing:border-box}',
    '#nwins *{box-sizing:border-box}',
    '#nwins h2{font-size:22px;line-height:1.25;margin:0 0 16px;font-weight:700;color:#2C2C2C}',
    '#nwins h3{font-size:15px;margin:0 0 10px;font-weight:500;color:#2C2C2C}',
    '#nwins a{text-decoration:none}',
    '.nwi-lead{font-size:17px;color:#5E6670;margin:0 0 4px;max-width:680px}',
    '.nwi-chk{font-size:13px;color:#7A828C;margin:0 0 22px}.nwi-chk a{color:#2C2C2C;font-weight:500}.nwi-chk a:hover,.nwi-fine a:hover,.nwi-faq a:hover{color:#FF444F}',
    '.nwi-panel{border:1px solid #E3E5E8;border-radius:8px;padding:26px 28px;background:#fff}',
    '.nwi-q{margin-bottom:20px}.nwi-chips{display:flex;flex-wrap:wrap;gap:10px}',
    '.nwi-chip{font:inherit;font-size:15px;border:1px solid #D5D9DE;border-radius:8px;padding:11px 16px;background:#fff;color:#2C2C2C;cursor:pointer;min-height:44px;display:inline-flex;align-items:center}',
    '.nwi-chip:hover{border-color:#2C2C2C}.nwi-chip.on{border-color:#FF444F;color:#FF444F}',
    '.nwi-res{margin-top:6px;background:#FFF1F2;border-radius:8px;padding:22px 24px}',
    '.nwi-k{font-size:12px;letter-spacing:.06em;color:#FF444F;font-weight:700;margin-bottom:6px}',
    '#nwins .nwi-res h2{margin-bottom:6px}.nwi-res p{margin:0 0 16px;color:#5E6670;font-size:15px}',
    '.nwi-plans{display:grid;grid-template-columns:1fr 1fr;gap:16px}',
    '.nwi-plan{background:#fff;border:1px solid #E3E5E8;border-radius:8px;padding:18px;display:flex;flex-direction:column}',
    '.nwi-pn{font-weight:700;font-size:17px}.nwi-pt{color:#7A828C;font-size:13px;margin:2px 0 12px}',
    '.nwi-pp{font-size:24px;font-weight:700;line-height:1.2}.nwi-pp small{display:block;font-size:13px;font-weight:400;color:#7A828C;margin-top:3px}',
    '.nwi-plan ul{margin:14px 0 16px;padding:0;list-style:none;flex:1}.nwi-plan li{font-size:14px;margin:6px 0;padding-left:22px;position:relative}',
    '.nwi-plan li:before{content:"";position:absolute;left:2px;top:5px;width:10px;height:6px;border-left:2px solid #FF444F;border-bottom:2px solid #FF444F;transform:rotate(-45deg)}',
    '#nwins .nwi-btn{display:flex;align-items:center;justify-content:center;line-height:1.2;text-align:center;background:#FF444F;color:#fff;border-radius:8px;padding:13px 14px;font-weight:500;font-size:16px;min-height:44px}',
    '#nwins .nwi-btn:hover{background:#E63B45}',
    '#nwins .nwi-btn2{display:flex;align-items:center;justify-content:center;line-height:1.2;text-align:center;border:1px solid #D5D9DE;border-radius:8px;padding:12px 14px;font-weight:500;font-size:15px;margin-top:8px;color:#2C2C2C;background:#fff}',
    '#nwins .nwi-btn2:hover{border-color:#2C2C2C}',
    '.nwi-note{background:#fff;border:1px solid #E3E5E8;border-radius:8px;padding:12px 14px;font-size:14px;margin-top:14px}',
    '.nwi-gw{margin-top:16px}#nwins .nwi-gwb{width:auto;display:inline-flex;background:#fff;font-family:inherit;cursor:pointer;margin-top:0}#nwins .nwi-gwb:hover{border-color:#2C2C2C}.nwi-gwf{margin-top:12px;background:#fff;border-radius:8px;overflow:hidden}.nwi-gwf iframe{display:block;width:100%;height:720px;border:0}@media(min-width:900px){.nwi-gwf iframe{height:340px}}',
    '.nwi-fine{font-size:13px;color:#7A828C;margin-top:14px}.nwi-fine a,.nwi-faq a{color:#2C2C2C;font-weight:500}',
    '.nwi-sec{margin-top:44px}',
    '.nwi-tabs{display:inline-flex;border:1px solid #D5D9DE;border-radius:8px;overflow:hidden;margin-bottom:16px}',
    '.nwi-tab{font:inherit;font-size:15px;padding:11px 18px;color:#5E6670;background:#fff;border:0;cursor:pointer;min-height:44px}.nwi-tab.on{background:#2C2C2C;color:#fff;font-weight:500}',
    '.nwi-tw{border:1px solid #E3E5E8;border-radius:8px;overflow-x:auto;background:#fff;-webkit-overflow-scrolling:touch}',
    '.nwi-t{border-collapse:separate;border-spacing:0;width:100%;font-size:14px;table-layout:fixed;min-width:880px}',
    '.nwi-t.two{min-width:460px}',
    '.nwi-t th,.nwi-t td{padding:12px;border-bottom:1px solid #EEF0F2;text-align:left;vertical-align:top;font-weight:400}',
    '.nwi-t tr:last-child td{border-bottom:0}',
    '.nwi-t .nwi-r{width:112px;color:#7A828C;font-size:13px;font-weight:500;position:sticky;left:0;background:#fff;z-index:1}',
    '.nwi-t thead th{font-size:15px;font-weight:700;padding-top:32px;position:relative;border-bottom:1px solid #E3E5E8}',
    '.nwi-t thead th small{display:block;font-weight:400;color:#7A828C;font-size:12px;margin-top:2px}',
    '.nwi-pick{position:absolute;top:8px;left:12px;background:#FF444F;color:#fff;font-size:11px;font-weight:700;letter-spacing:.05em;padding:3px 7px;border-radius:8px}',
    '.nwi-t .nwi-hi{background:#FFF8F8}.nwi-t td b{font-size:16px}.nwi-sm{color:#7A828C;font-size:13px}.nwi-see{color:#7A828C;font-size:13px}',
    '#nwins .nwi-t .nwi-btn{padding:10px 6px;font-size:14px}',
    '.nwi-ph{font-size:18px;font-weight:700;color:#2C2C2C;line-height:1.2}',
    '.nwi-pu{font-size:12px;color:#7A828C;margin-top:2px}',
    '.nwi-pe{font-size:12px;color:#5E6670;line-height:1.4;margin-top:10px}',
    '.nwi-pe span{display:inline-block;font-size:10px;font-weight:700;letter-spacing:.06em;color:#5E6670;background:#F3F4F6;border-radius:8px;padding:2px 6px;margin-right:6px}',
    '.nwi-prs{margin-top:10px;border-top:1px solid #EEF0F2}',
    '.nwi-prs div{display:flex;justify-content:space-between;gap:8px;font-size:13px;padding:5px 0;border-bottom:1px solid #EEF0F2}',
    '.nwi-prs span{color:#7A828C}.nwi-prs b{font-weight:500;font-size:13px !important;color:#2C2C2C;font-variant-numeric:tabular-nums;white-space:nowrap}',
    '.nwi-hi .nwi-prs,.nwi-hi .nwi-prs div{border-color:#F3E4E5}',
    '.nwi-pnote{font-size:12px;color:#7A828C;margin-top:8px}',
    /* Provider names that stay in view while the table scrolls past (see fixHead). */
    '#nwi-fix{font-family:Roboto,"Helvetica Neue",Arial,sans-serif;color:#2C2C2C;line-height:1.45;text-align:left;box-sizing:border-box;position:fixed;z-index:900;overflow:hidden;background:#fff;border:1px solid #E3E5E8;border-top:0;border-radius:0 0 8px 8px;box-shadow:0 10px 18px -12px rgba(20,24,31,.28);display:none}',
    '#nwi-fix *{box-sizing:border-box}#nwi-fix table{margin:0}#nwi-fix thead th{padding-top:12px;padding-bottom:10px;border-bottom:0;vertical-align:bottom}#nwi-fix .nwi-pick{position:static;display:block;width:-moz-fit-content;width:fit-content;margin:0 0 4px}',
    '.nwi-swipe{display:none;font-size:13px;color:#7A828C;margin:8px 0 0}',
    '.nwi-pink{background:#FFF1F2;border-radius:8px;padding:28px}',
    /* Country search (Jonathan, 18 Dec: the highlighted row was the same
     * pink as the box behind it; "make it smoother and more premium").
     * The list now floats over the page as a white panel with a soft
     * shadow, the chosen row is a neutral grey, and the letters typed
     * are shown in bold. */
    '.nwi-search{position:relative;max-width:640px}',
    '.nwi-mag{position:absolute;left:16px;top:18px;color:#7A828C;pointer-events:none}',
    '.nwi-search input{font:inherit;font-size:17px;width:100%;height:56px;border:1px solid #D5D9DE;border-radius:8px;padding:0 16px 0 46px;background:#fff;color:#2C2C2C;outline:0;-webkit-appearance:none;box-shadow:0 1px 2px rgba(20,24,31,.04);transition:border-color .15s,box-shadow .15s}',
    '.nwi-search input::placeholder{color:#8A9199}',
    '.nwi-search input::-webkit-search-cancel-button{-webkit-appearance:none;display:none}',
    '.nwi-search input:hover{border-color:#B9BFC6}',
    '.nwi-search input:focus{border-color:#2C2C2C;box-shadow:0 0 0 4px rgba(44,44,44,.08)}',
    '.nwi-dd{position:absolute;left:0;right:0;top:64px;z-index:20;background:#fff;border:1px solid #E6E8EB;border-radius:8px;padding:6px;box-shadow:0 16px 40px rgba(20,24,31,.14),0 2px 6px rgba(20,24,31,.06);animation:nwi-in .14s ease-out}',
    '@keyframes nwi-in{from{opacity:0;transform:translateY(-4px)}to{opacity:1;transform:none}}',
    '@media(prefers-reduced-motion:reduce){.nwi-dd{animation:none}}',
    '.nwi-dd a{display:flex;align-items:center;justify-content:space-between;gap:12px;min-height:46px;padding:0 12px;border-radius:8px;font-size:16px;color:#2C2C2C;font-weight:400;transition:background-color .1s}',
    '.nwi-dd a b{font-weight:700}',
    '.nwi-dd a i{font-style:normal;font-size:13px;color:#8A9199;white-space:nowrap;opacity:0;transition:opacity .1s}',
    '.nwi-dd a.on{background:#F3F4F6}.nwi-dd a.on i{opacity:1}',
    '.nwi-dd div{padding:14px 12px;color:#5E6670;font-size:14px;line-height:1.45}',
    '.nwi-pop{margin:22px 0 8px;font-size:13px;color:#7A828C;font-weight:500;letter-spacing:.04em}',
    '.nwi-all{margin-top:16px}.nwi-all summary{cursor:pointer;font-weight:500;font-size:15px;margin-bottom:12px}',
    '.nwi-cards{display:grid;grid-template-columns:repeat(3,1fr);gap:16px;margin-top:16px}',
    '#nwins .nwi-card{display:block;border:1px solid #E3E5E8;border-radius:8px;padding:18px;color:#2C2C2C;background:#fff}#nwins .nwi-card:hover{border-color:#2C2C2C}',
    '.nwi-card b{display:block;font-size:16px;margin-bottom:4px}.nwi-card span{font-size:14px;color:#5E6670}',
    '.nwi-two{display:grid;grid-template-columns:1fr 1fr;gap:16px}',
    '.nwi-box{border:1px solid #E3E5E8;border-radius:8px;padding:22px 24px}.nwi-box p{margin:0 0 10px;font-size:15px;color:#5E6670}.nwi-box p:last-child{margin:0}',
    '.nwi-faq details{border:1px solid #E3E5E8;border-radius:8px;padding:0 18px;margin-bottom:10px;background:#fff}',
    '.nwi-faq summary{cursor:pointer;font-weight:500;font-size:16px;padding:16px 0}.nwi-faq p{margin:0 0 16px;font-size:15px;color:#5E6670}',
    'body.nwins-on .quick_stack_insurance{display:none !important}',
    /* The old page sat in a row beside a narrow 'More to explore' column;
     * the new page takes the full width, and the menu has those links. */
    '.nwins-host{display:block !important}',
    '.nwins-host>._5th_column{display:none !important}',
    /* Same width as the new header and footer (1200 box, 24 padding), and the
     * picture banner above follows it (Jonathan, 18 Dec: 'width needs to be the new width'). */
    /* Edge to edge with the header: its logo starts and its last link ends
     * exactly where this page and the banner do. The header centres in the
     * window without the scrollbar and the page with it, so --nwi-sb (the
     * scrollbar's width, set below) takes out that half-scrollbar shift. */
    '@media(min-width:768px){#nwins{width:min(1152px,calc(100vw - 48px - var(--nwi-sb,0px)))}}',
    '@media(min-width:992px){body.nwins-on .header_section .section_container_large{max-width:1152px !important;width:calc(100vw - 48px - var(--nwi-sb,0px)) !important;position:relative;left:calc(var(--nwi-sb,0px) / -2)}}',
    '@media(max-width:767px){#nwins{margin-top:0}.nwi-lead{font-size:16px}.nwi-panel{padding:18px 16px}.nwi-res{padding:18px 16px}.nwi-plans,.nwi-cards,.nwi-two{grid-template-columns:1fr}.nwi-pink{padding:20px 16px}.nwi-swipe{display:block}.nwi-t .nwi-r{width:92px}.nwi-tabs{display:flex}.nwi-tab{flex:1;padding:11px 8px;font-size:14px}.nwi-sec{margin-top:36px}}'
  ].join('');


  /* V2 look. Every rule starts with .nwi-v2 (a class on <body>), so none of
   * it reaches the page as it is today. Corners stay 8px (house rule). */
  var CSS2 = [
    '.nwi-v2 .header_section,.nwi-v2 .global_padding>.section-4{display:none !important}',
    '.nwi-v2 .nwins-host{padding-bottom:0 !important}.nwi-v2 #form-block-5{margin-bottom:0 !important}',
    '.nwi-v2 #nwins{--t:#2C2C2C;--m:#6B7380;font-size:17px;line-height:1.6;margin:69px 0 80px}',
    '.nwi-v2 #nwins h2{font-size:30px;line-height:1.2;margin:0 0 16px;font-weight:700}',
    '.nwi-v2 #nwins h3{font-size:17px;font-weight:600;margin:0 0 10px}',
    '.nwi-v2 #nwins p{font-size:17px;line-height:1.6;color:var(--t);max-width:68ch}',
    '.nwi-v2 #nwins .nwi-sec{margin-top:80px}',
    '.nwi-v2 .nwi-hero{display:grid;grid-template-columns:minmax(0,55fr) minmax(0,45fr);gap:48px;align-items:center}',
    '.nwi-v2 .nwi-hl{display:flex;flex-direction:column;justify-content:center;min-width:0}',
    '.nwi-v2 #nwins .header_h1{font-size:40px !important;line-height:1.15;font-weight:700 !important;color:#2C2C2C !important;margin:0 0 12px;text-align:left !important;max-width:none}',
    '.nwi-v2 #nwins .header_h2{font-size:18px !important;line-height:1.6;font-weight:400 !important;color:#2C2C2C !important;margin:0 0 24px;text-align:left !important;max-width:100%;width:auto !important;min-width:0;white-space:normal !important}',
    '.nwi-v2 .nwi-hp{display:grid;grid-template-columns:1fr 1fr;gap:16px;margin:0 0 16px}',
    '.nwi-v2 .nwi-mini{background:#FFF1F2;border-radius:8px;padding:14px 16px;display:flex;flex-direction:column;align-items:flex-start}',
    '.nwi-v2 .nwi-mini .nwi-pick{position:static;margin-bottom:8px}',
    '.nwi-v2 .nwi-mn{font-size:20px;font-weight:700;line-height:1.25}.nwi-v2 .nwi-mn small{font-size:14px;font-weight:400;color:var(--m);margin-left:6px}',
    '.nwi-v2 .nwi-mp{font-size:24px;font-weight:700;line-height:1.2;margin-top:6px}.nwi-v2 .nwi-mu{font-size:14px;color:var(--m);margin-bottom:12px}',
    '.nwi-v2 #nwins .nwi-mini .nwi-btn{align-self:stretch}',
    '.nwi-v2 #nwins .nwi-chk{font-size:14px;color:var(--m);margin:0;max-width:none}',
    /* The photo is a landscape box that sits level with the text beside it (Jonathan, 20 Dec: option A). */
    '.nwi-v2 .nwi-hr{position:relative;aspect-ratio:4/3;border-radius:8px;overflow:hidden;background:#F3F4F6}',
    '.nwi-v2 .nwi-hr img{position:absolute;left:0;top:0;width:100% !important;height:100% !important;max-width:none;object-fit:cover;display:block}',
    '.nwi-v2 #nwins .nwi-btn{padding:10px 16px;min-height:40px;font-size:15px}',
    '.nwi-v2 #nwins .nwi-btn2{padding:10px 16px;min-height:40px;font-size:15px}',
    '.nwi-v2 #nwins .nwi-out{background:#fff;color:#2C2C2C;border:1px solid #C9CED4}.nwi-v2 #nwins .nwi-out:hover{background:#fff;border-color:#2C2C2C}',
    '.nwi-v2 .nwi-tab{font-size:15px;min-height:40px;padding:8px 16px}',
    '.nwi-v2 .nwi-t{font-size:15px;line-height:1.5}.nwi-v2 .nwi-t td{color:#2C2C2C}',
    '.nwi-v2 .nwi-t .nwi-r{font-size:14px;color:#6B7380}',
    '.nwi-v2 .nwi-t thead th{font-size:20px;line-height:1.25;padding-top:40px;border-top:2px solid transparent}.nwi-v2 .nwi-t thead th small{font-size:14px;color:#6B7380}',
    '.nwi-v2 .nwi-pick{font-size:12px;padding:3px 8px}',
    '.nwi-v2 .nwi-t .nwi-hi{background:#FFF1F2}.nwi-v2 .nwi-t thead th.nwi-hi{border-top:2px solid #FF444F}',
    /* On iPhones the label column, which stays put while the table is swiped,
     * left hairline gaps at its edges where the pink pick columns and their red
     * top line showed through (Jonathan's screenshot, 20 Dec). A white edge on
     * both sides and a white top line close them. */
    '.nwi-v2 .nwi-t .nwi-r{box-shadow:-6px 0 0 #fff,2px 0 0 #fff;z-index:2}.nwi-v2 .nwi-t thead th.nwi-r{border-top-color:#fff}',
    '.nwi-v2 .nwi-t td b{font-size:24px;line-height:1.2}',
    '.nwi-v2 .nwi-ph{font-size:24px}',
    '.nwi-v2 .nwi-pu,.nwi-v2 .nwi-pnote,.nwi-v2 .nwi-sm,.nwi-v2 .nwi-see,.nwi-v2 .nwi-pe{font-size:14px;color:#6B7380}',
    '.nwi-v2 .nwi-pe span{font-size:12px;color:#6B7380}',
    '.nwi-v2 .nwi-prs div{font-size:14px}.nwi-v2 .nwi-prs span{color:#6B7380}.nwi-v2 .nwi-prs b{font-size:14px !important}',
    '.nwi-v2 .nwi-hi .nwi-prs,.nwi-v2 .nwi-hi .nwi-prs div{border-color:#F6D9DB}',
    '.nwi-v2 #nwins .nwi-t .nwi-btn{padding:10px 8px;font-size:15px}',
    '.nwi-v2 #nwi-fix thead th{padding-top:12px}',
    '.nwi-v2 .nwi-panel{padding:20px 24px}',
    '.nwi-v2 .nwi-chip{padding:8px 14px;min-height:38px;font-size:15px}',
    '.nwi-v2 .nwi-pt,.nwi-v2 .nwi-pp small{font-size:14px;color:var(--m)}.nwi-v2 .nwi-plan li{font-size:15px}.nwi-v2 .nwi-pn{font-size:20px}',
    '.nwi-v2 .nwi-note{font-size:15px}.nwi-v2 .nwi-fine{font-size:14px;color:var(--m)}',
    '.nwi-v2 .nwi-pink{background:none;padding:0}.nwi-v2 .nwi-pop{font-size:14px;color:var(--m)}.nwi-v2 .nwi-all summary{font-size:17px}',
    '.nwi-v2 .nwi-cards{gap:20px 48px;margin-top:40px}',
    '.nwi-v2 #nwins .nwi-card{border:0;border-radius:0;padding:0;background:none}',
    '.nwi-v2 .nwi-card b{font-size:17px;font-weight:600;margin-bottom:2px}.nwi-v2 #nwins .nwi-card:hover b{color:#FF444F}.nwi-v2 .nwi-card span{font-size:14px;color:var(--m)}',
    '.nwi-v2 .nwi-two{gap:48px}.nwi-v2 .nwi-box{border:0;border-radius:0;padding:0}',
    '.nwi-v2 #nwins .nwi-box p{color:var(--t);margin:0 0 12px}.nwi-v2 #nwins .nwi-box p:last-child{margin:0}',
    '.nwi-v2 .nwi-faq details{border:0;border-bottom:1px solid #E3E5E8;border-radius:0;padding:0;margin:0;background:none}',
    '.nwi-v2 .nwi-faq h2+details{border-top:1px solid #E3E5E8}',
    '.nwi-v2 .nwi-faq summary{font-size:18px;font-weight:600;padding:18px 0}.nwi-v2 #nwins .nwi-faq p{margin:0 0 18px;color:var(--t)}',
    '@media(max-width:991px){.nwi-v2 .nwi-hero{grid-template-columns:1fr;gap:24px}.nwi-v2 .nwi-hr{aspect-ratio:auto;height:240px}.nwi-v2 #nwins .header_h1{font-size:34px !important}}',
    '@media(max-width:767px){.nwi-v2 #nwins{font-size:16px;margin:80px 0 56px}.nwi-v2 #nwins p{font-size:16px}.nwi-v2 #nwins h2{font-size:24px}.nwi-v2 #nwins .header_h1{font-size:30px !important}.nwi-v2 #nwins .header_h2{font-size:17px !important}.nwi-v2 #nwins .nwi-sec{margin-top:56px}.nwi-v2 .nwi-hr{height:200px}.nwi-v2 .nwi-panel{padding:16px}.nwi-v2 .nwi-t thead th{font-size:17px}.nwi-v2 .nwi-ph,.nwi-v2 .nwi-t td b{font-size:20px}.nwi-v2 .nwi-two{gap:40px}.nwi-v2 .nwi-cards{gap:18px}.nwi-v2 .nwi-tab{padding:8px}}',
    '@media(max-width:479px){.nwi-v2 .nwi-hp{grid-template-columns:1fr}}'
  ].join('');

  function mini(k, plan, pr) {
    return '<div class="nwi-mini"><span class="nwi-pick">OUR PICK</span><div class="nwi-mn">' + esc(NAMES[k]) + '<small>' + plan + '</small></div><div class="nwi-mp">' + pr[0] + '</div><div class="nwi-mu">' + pr[1] + '</div>' + go(k, 'See prices', 'hero') + '</div>';
  }

  function build() {
    var old = document.querySelector('.quick_stack_insurance') || (document.querySelector('.collection-list-wrapper-insurance') || {}).parentElement;
    var unhide = function () { ['nwins-pre', 'nwins-hp'].forEach(function (id) { var pre = document.getElementById(id); if (pre && pre.parentNode) pre.parentNode.removeChild(pre); }); };
    if (!old || document.getElementById('nwins')) { unhide(); return; }
    readLinks();
    if (!LINK.genki || !LINK.safetywing) { unhide(); return; } // never show a page without its links
    var st = document.createElement('style'); st.textContent = CSS + (V2 ? CSS2 : ''); document.head.appendChild(st);
    var root = document.createElement('div'); root.id = 'nwins';
    var tab = 'travel';
    var P_LEAD = '<p class="nwi-lead">Travel and health insurance for living and working abroad, compared in plain English.</p>';
    var P_CHK = '<p class="nwi-chk">Prices read from each provider on ' + CHECKED + ' &nbsp;&middot;&nbsp; <a href="#nwi-how">How we compare</a> &nbsp;&middot;&nbsp; <a href="#nwi-paid">How Nomadwise is paid</a></p>';
    var P_A = '<div id="nwi-a">' + picker() + '</div>';
    var P_B = '<div class="nwi-sec" id="nwi-b"><h2>Compare the plans side by side</h2><div class="nwi-tabs" role="tablist"><button type="button" class="nwi-tab on" data-tab="travel">Travelling, up to a year</button><button type="button" class="nwi-tab" data-tab="long">Living abroad, long term</button></div><div id="nwi-tbl">' + table(TRAVEL) + '</div><p class="nwi-swipe">Swipe sideways to see all the providers.</p></div>';
    var P_C = '<div class="nwi-sec" id="nwi-c">' + countries() + '<div class="nwi-cards">' + MORE.map(function (m) { return '<a class="nwi-card" href="' + m[2] + '"><b>' + m[0] + '</b><span>' + m[1] + '</span></a>'; }).join('') + '</div></div>';
    var P_END = '<div class="nwi-sec nwi-two"><div class="nwi-box" id="nwi-how"><h2>How we compare</h2><p>We read each provider\'s own prices and policy wording and put the same facts side by side: the price, the overall limit, what you pay first, how long it runs and how it treats your home country.</p><p>Every plan gets a "Keep in mind" line, because the drawback matters as much as the price. Where a provider does not state a figure, we say "See their site" and do not guess.</p></div>' +
      '<div class="nwi-box" id="nwi-paid"><h2>How Nomadwise is paid</h2><p>Some links on this page are affiliate links. If you buy through one, we may earn a commission at no extra cost to you.</p><p>That keeps Nomadwise free to use. It does not change the facts we show, and providers cannot pay to alter them.</p></div></div>' +
      '<div class="nwi-sec nwi-faq"><h2>Questions people ask</h2>' + FAQ.map(function (f) { return '<details><summary>' + f[0] + '</summary><p>' + f[1] + '</p></details>'; }).join('') + '</div>';
    if (V2) {
      /* Hero, comparison, questions, country search and topic links, then the rest. */
      root.innerHTML = '<div class="nwi-hero"><div class="nwi-hl"><div id="nwi-h1"></div><div class="nwi-hp">' + mini('genki', 'Traveler', GP) + mini('safetywing', 'Essential', SP) + '</div>' + P_CHK + '</div><div class="nwi-hr" id="nwi-hr"></div></div>' +
        P_B + '<div class="nwi-sec" id="nwi-a">' + picker() + '</div>' + P_C + P_END;
    } else {
      root.innerHTML = P_LEAD + P_CHK + P_A + P_B + P_C + P_END;
    }
    old.parentNode.insertBefore(root, old);
    document.body.classList.add('nwins-on');
    if (V2) {
      /* The page's own H1, its line under it and its photo move into the new
       * hero: the same elements and the same words, in a new place. */
      var hs = document.querySelector('.header_section'), slot = document.getElementById('nwi-h1');
      var h1 = hs && hs.querySelector('h1'), sub = hs && hs.querySelector('.header_h2'), pic = hs && hs.querySelector('.section_header_image');
      if (h1) slot.appendChild(h1);
      if (sub) slot.appendChild(sub);
      if (pic) { pic.removeAttribute('sizes'); pic.setAttribute('sizes', '(max-width: 991px) 100vw, 520px'); pic.setAttribute('loading', 'eager'); pic.className = ''; document.getElementById('nwi-hr').appendChild(pic); }
      document.body.classList.add('nwi-v2');
    }
    var sbar = function () { try { document.documentElement.style.setProperty('--nwi-sb', Math.max(0, window.innerWidth - document.documentElement.clientWidth) + 'px'); } catch (e) {} };
    sbar(); window.addEventListener('resize', sbar);
    var host = document.getElementById('nwins');
    if (host && host.parentElement) host.parentElement.classList.add('nwins-host');
    ph('ins_preview_view', {});

    root.addEventListener('click', function (e) {
      var gw = e.target.closest && e.target.closest('.nwi-gwb');
      if (gw) {
        var box = gw.parentNode.querySelector('.nwi-gwf'), open = gw.getAttribute('aria-expanded') === 'true';
        if (!open && !box.firstChild) {
          var fr = document.createElement('iframe');
          fr.title = 'Genki price calculator'; fr.setAttribute('scrolling', 'no'); fr.src = gw.getAttribute('data-src');
          box.appendChild(fr);
          ph('ins_widget_open', { len: ANS.len, visa: ANS.visa, age: ANS.age });
        }
        box.hidden = open; gw.setAttribute('aria-expanded', open ? 'false' : 'true');
        gw.textContent = open ? 'Open Genki\'s price calculator' : 'Close the calculator';
        return;
      }
      var t = e.target.closest ? e.target.closest('[data-q],[data-tab],[data-p],[data-c]') : null;
      if (!t) return;
      if (t.hasAttribute('data-q')) {
        ANS[t.getAttribute('data-q')] = t.getAttribute('data-v');
        ph('ins_picker_answer', { question: t.getAttribute('data-q'), answer: t.getAttribute('data-v') });
        var y = window.pageYOffset;
        document.getElementById('nwi-a').innerHTML = picker();
        window.scrollTo(0, y);
        if (ANS.len && ANS.visa && ANS.age) ph('ins_picker_result', { len: ANS.len, visa: ANS.visa, age: ANS.age });
      } else if (t.hasAttribute('data-tab')) {
        tab = t.getAttribute('data-tab');
        [].forEach.call(root.querySelectorAll('.nwi-tab'), function (b) { b.classList.toggle('on', b === t); });
        document.getElementById('nwi-tbl').innerHTML = table(tab === 'long' ? LONG : TRAVEL);
        fixReset();
        if (tab === 'long') root.querySelector('.nwi-t').classList.add('two');
        ph('ins_tab', { tab: tab });
      } else if (t.hasAttribute('data-p')) {
        ph('ins_provider_click', { provider: t.getAttribute('data-p'), from: t.getAttribute('data-from') });
      } else if (t.hasAttribute('data-c')) {
        ph('ins_country_pick', { country: t.getAttribute('data-c') });
      }
    });

    /* The site's body does not let position:sticky work, so the row of
     * provider names is copied into a bar fixed under the site header. It
     * shows while the table is passing under the header and goes once the
     * table's buttons have scrolled away (Jonathan, 18 Dec). */
    var fixEl = document.createElement('div'); fixEl.id = 'nwi-fix'; fixEl.setAttribute('aria-hidden', 'true');
    document.body.appendChild(fixEl); /* not inside #nwins: its transform would capture a fixed box */
    var fixRaf = 0;
    function fixHead() {
      fixRaf = 0;
      var t = document.querySelector('#nwi-tbl .nwi-t'), w = t && t.parentNode;
      if (!t) { fixEl.style.display = 'none'; return; }
      var hd = document.querySelector('.nwh'), top = hd ? Math.max(0, Math.round(hd.getBoundingClientRect().bottom)) : 60;
      var tr = t.getBoundingClientRect(), wr = w.getBoundingClientRect(), th = t.tHead.getBoundingClientRect();
      if (th.bottom >= top || tr.bottom < top + 90) { fixEl.style.display = 'none'; return; }
      if (fixEl.getAttribute('data-for') !== t.getAttribute('data-n')) {
        var cols = '';
        for (var i = 0; i < t.tHead.rows[0].cells.length; i++) cols += '<col style="width:' + t.tHead.rows[0].cells[i].getBoundingClientRect().width + 'px">';
        fixEl.innerHTML = '<table class="nwi-t" style="min-width:0;table-layout:fixed"><colgroup>' + cols + '</colgroup><thead>' + t.tHead.innerHTML + '</thead></table>';
        fixEl.setAttribute('data-for', t.getAttribute('data-n'));
      }
      var ft = fixEl.firstChild;
      ft.style.width = tr.width + 'px';
      ft.style.transform = 'translateX(' + (tr.left - wr.left - 1) + 'px)';
      fixEl.style.top = top + 'px'; fixEl.style.left = wr.left + 'px'; fixEl.style.width = wr.width + 'px';
      fixEl.style.display = 'block';
    }
    function fixSoon() { if (!fixRaf) fixRaf = (window.requestAnimationFrame || setTimeout)(fixHead, 16); }
    function fixReset() { fixEl.removeAttribute('data-for'); fixSoon(); }
    window.addEventListener('scroll', fixSoon, { passive: true });
    window.addEventListener('resize', fixReset);
    root.addEventListener('scroll', fixSoon, true);

    var inp = document.getElementById('nwi-in'), dd = document.getElementById('nwi-dd');
    var cur = 0;
    function esc(t) { return t.replace(/&/g, '&amp;').replace(/</g, '&lt;'); }
    function mark(name, v) {
      var k = name.toLowerCase().indexOf(v);
      if (k < 0) return esc(name);
      return esc(name.slice(0, k)) + '<b>' + esc(name.slice(k, k + v.length)) + '</b>' + esc(name.slice(k + v.length));
    }
    function rows() { return dd.querySelectorAll('a'); }
    function point(n) {
      var r = rows(); if (!r.length) return;
      cur = (n + r.length) % r.length;
      for (var k = 0; k < r.length; k++) r[k].className = k === cur ? 'on' : '';
    }
    function shut() { dd.hidden = true; inp.setAttribute('aria-expanded', 'false'); }
    function show() {
      var v = inp.value.trim().toLowerCase();
      if (!v) { dd.innerHTML = ''; shut(); return; }
      /* Countries that start with what was typed come first. Ones that only
       * contain it are added from the second letter on, so one letter does
       * not bring up a list of loosely related names. */
      var hit = CTY.filter(function (s) { return cname(s).toLowerCase().indexOf(v) === 0 || s.replace(/-/g, ' ').indexOf(v) === 0; });
      if (v.length > 1) CTY.forEach(function (s) { if (hit.indexOf(s) < 0 && cname(s).toLowerCase().indexOf(v) > 0) hit.push(s); });
      dd.innerHTML = hit.length ? hit.slice(0, 6).map(function (s) { return '<a role="option" href="' + curl(s) + '" data-c="' + s + '"><span>' + mark(cname(s), v) + '</span><i>Insurance guide</i></a>'; }).join('')
        : '<div>No guide for that country yet. The comparison above covers plans that work worldwide.</div>';
      dd.hidden = false; inp.setAttribute('aria-expanded', 'true');
      point(0);
    }
    inp.addEventListener('input', show);
    inp.addEventListener('focus', function () { if (inp.value.trim()) show(); });
    dd.addEventListener('mousemove', function (e) {
      var a = e.target.closest ? e.target.closest('a') : null; if (!a) return;
      var r = rows(); for (var k = 0; k < r.length; k++) if (r[k] === a && k !== cur) point(k);
    });
    inp.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowDown') { e.preventDefault(); if (dd.hidden) show(); else point(cur + 1); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); point(cur - 1); }
      else if (e.key === 'Escape') { shut(); }
      else if (e.key === 'Enter') { var a = rows()[cur]; if (a && !dd.hidden) { e.preventDefault(); ph('ins_country_pick', { country: a.getAttribute('data-c') }); location.href = a.getAttribute('href'); } }
    });
    document.addEventListener('click', function (e) { if (!e.target.closest || !e.target.closest('.nwi-search')) shut(); });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', build); else build();
})();
