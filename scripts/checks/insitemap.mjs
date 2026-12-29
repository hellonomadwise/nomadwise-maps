// Read only: is the live sitemap well formed, and which addresses are missing.
// ONLY=all checks every live coliving page linked from /coliving; otherwise a
// comma list of paths (coworking/x) or coliving slugs. Uses each page's status too.
const B = 'https://www.nomadwise.io/';
const r = await fetch(B + 'sitemap.xml?x=' + Date.now()), t = await r.text();
const E = [...t.matchAll(/<url>([\s\S]*?)<\/url>/g)].map(m => m[1]);
const g = (e, k) => (e.match(new RegExp(`<${k}>\\s*([^<]*?)\\s*</${k}>`)) || [])[1];
const L = E.map(e => g(e, 'loc'));
console.log('RES status', r.status, 'open', (t.match(/<url>/g) || []).length, 'close', (t.match(/<\/url>/g) || []).length, 'loc', (t.match(/<loc>/g) || []).length, (t.match(/<\/loc>/g) || []).length, 'urlset', /<urlset[^>]*>/.test(t), /<\/urlset>\s*$/.test(t), 'entries', L.length, 'coliving', L.filter(x => x?.includes('/coliving')).length);
const left = t.replace(/<url>[\s\S]*?<\/url>/g, '').replace(/\s+/g, ' ').trim(); console.log('RES outside entries', left.slice(0, 400));
E.filter(e => /\n[ \t]+</.test(e)).forEach(e => console.log('RES INDENT', JSON.stringify(e)));
const seen = {}; L.forEach(x => seen[x] = (seen[x] || 0) + 1);
console.log('RES twice', Object.entries(seen).filter(x => x[1] > 1).map(x => x[0] + ' x' + x[1]).join(' ') || 'none');
E.forEach((e, i) => { const u = g(e, 'loc'), d = g(e, 'lastmod'), p = g(e, 'priority'); if (!u || !/^https:\/\/www\.nomadwise\.io(\/[^\s]*)?$/.test(u) || (d && isNaN(Date.parse(d))) || (d && Date.parse(d) > Date.now()) || (/coliving/.test(u) && (!d || !p))) console.log('RES ODD', i, u, d, p); });
const S = process.env.ONLY.split(',').map(s => B + (s.includes('/') || s === 'coliving' ? s : 'coliving/' + s));
for (const u of S) if (!seen[u]) { const q = await fetch(u); console.log('RES MISSING', u.slice(B.length), 'page', q.status); }
console.log('RES asked', S.length);
if (process.env.WIDTHS?.includes('1440')) { const W = new Set(S); for (const u of L.filter(x => x?.includes('/coliving') && !W.has(x))) console.log('RES EXTRA', u, (await fetch(u)).status); }
