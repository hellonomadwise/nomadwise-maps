// Read only: the email addresses a home gives on its own website (front page and
// its contact, FAQ, legal or booking pages). ONLY = addresses separated by spaces. Plain
// requests, a few pages a site, nothing filled in or sent. Stops at a 403, 429
// or a human check.
const L = (process.env.ONLY || '').split(/ +/).filter(Boolean).slice(0, 120);
const UA = { 'User-Agent': 'Mozilla/5.0 (Nomadwise page check)' };
const cf = h => { const k = parseInt(h.slice(0, 2), 16); let o = ''; for (let i = 2; i < h.length; i += 2) o += String.fromCharCode(parseInt(h.slice(i, i + 2), 16) ^ k); return o; };
const mails = t => { t = t.replace(/&#64;|&commat;|%40|\\u0040/gi, '@').replace(/&#46;/g, '.').replace(/\\u003[ce]/gi, ' ');
  const o = [...t.matchAll(/data-cfemail="([0-9a-f]+)"|email-protection#([0-9a-f]+)/g)].map(m => cf(m[1] || m[2]));
  for (const m of t.matchAll(/[a-z0-9][a-z0-9._+-]{0,40}@[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,10}/gi)) o.push(m[0]);
  return o.map(x => x.toLowerCase()).filter(x => !/\.(png|jpe?g|webp|svg|gif|js|css)$|sentry|wixpress|example\.|domain\.com|email\.com|godaddy|@2x|\.\d/.test(x)); };
const get = async u => { const r = await fetch(u, { headers: UA, redirect: 'follow', signal: AbortSignal.timeout(20000) }); return [r.status, r.url, await r.text()]; };
let k = 0;
await Promise.all([...Array(8)].map(async () => { while (k < L.length) {
  const u = L[k++], got = {}; let note = '';
  try {
    const [s, at, h] = await get(u);
    if (s === 403 || s === 429 || /cf-chl|sgcaptcha|captcha-delivery/.test(h.slice(0, 4000))) { console.log('RES', u, 'STOP', s); continue; }
    mails(h).forEach(x => (got[x] = got[x] || []).push('front'));
    const host = new URL(at).host.replace('www.', ''), pages = [...new Set([...h.matchAll(/href=["']([^"'#?]+)/g)].map(m => { try { return new URL(m[1], at).href; } catch { return ''; } }))]
      .filter(x => x.includes(host) && /contact|kontakt|contatt|contato|faq|about|legal|imprint|impressum|privacy|aviso|terms|book/i.test(x.split(host)[1] || '') && !/\.(css|js|png|jpe?g|webp|pdf|xml)$/i.test(x))
      .sort((a, b) => /contact|kontakt|contatt|contato/i.test(b) - /contact|kontakt|contatt|contato/i.test(a)).slice(0, 5);
    for (const p of pages) { const [s2, , t] = await get(p).catch(() => [0, '', '']); if (s2 === 403 || s2 === 429) { note = 'stopped at ' + s2; break; } mails(t).forEach(x => (got[x] = got[x] || []).push(p.split(host)[1].slice(0, 40))); await new Promise(r => setTimeout(r, 400)); }
  } catch (e) { note = String(e.cause?.code || e.message).slice(0, 60); }
  console.log('RES', u, JSON.stringify(Object.fromEntries(Object.entries(got).map(([a, b]) => [a, [...new Set(b)].slice(0, 3)]))), note);
} }));
