// Read only: what a home's own website says about its shortest stay. ONLY = addresses, comma separated.
// At most five pages a home, one at a time, with a pause. The first 401, 403 or 429, or a human check, ends that home.
import { chromium } from 'playwright';
const b = await chromium.launch(), list = process.env.ONLY.split(',').map(u => 'https://' + u);
const RX = /min(imum|\.)?\s*(length of )?(stay|night|booking|rental|contract|term|period|of \d)|(stay|book|rent)[^.|]{0,40}(at least|from|minimum)[^.|]{0,20}(night|day|week|month)|at least[^.|]{0,20}(night|day|week|month)|as short as|short(est|er)?[- ](stay|term)|estancia m[ií]nima|m[ií]nimo[^.|]{0,20}(noche|d[ií]a|semana|mes|noite)|(night|noche|noite)s? minimum|(night|day|week|month)s? min\b|soggiorno minimo|by the (night|day|week)|per week|weekly (stay|rate|price)|\d+\s*(night|day|week)s?\s*(minimum|or more)|how long can/ig;
const groups = {}; for (const u of list) (groups[new URL(u).hostname] ||= []).push(u);
const Q = Object.values(groups);
async function read(u) {
  const seen = new Set(), out = []; let todo = [u], n = 0; const p = await b.newPage({ viewport: { width: 1300, height: 1400 } });
  try {
    while (todo.length && n < 5) {
      const x = todo.shift(); if (seen.has(x)) continue; seen.add(x); n++;
      let r; try { r = await p.goto(x, { waitUntil: 'domcontentloaded', timeout: 40000 }); } catch (e) { out.push('no answer ' + x); continue; }
      const st = r ? r.status() : 0; if ([401, 403, 429].includes(st)) { out.push('STOP ' + st); break; }
      await p.waitForTimeout(3500); for (let i = 0; i < 4; i++) { await p.mouse.wheel(0, 1500); await p.waitForTimeout(300); }
      const o = await p.evaluate(() => ({ t: (document.body ? document.body.textContent && [...document.body.querySelectorAll('p,li,h1,h2,h3,h4,h5,h6,td,summary,div,span,label')].filter(e => ![...e.children].some(c => /^(P|LI|H\d|TD|DIV|UL|TABLE|SECTION)$/.test(c.tagName)) && !/^(SCRIPT|STYLE)$/.test(e.tagName)).map(e => e.textContent.replace(/\s+/g, ' ').trim()).filter(Boolean) : []) || [], l: [...document.links].map(a => [a.href.split('#')[0], (a.textContent || '').trim()]) }));
      const all = o.t.join(' | '); if (/verify you are human|checking your browser|captcha challenge/i.test(all) && all.length < 1500) { out.push('STOP human check'); break; }
      const hit = [...new Set(o.t.filter(s => s.length < 700 && s.match(RX)))]; hit.slice(0, 9).forEach(s => out.push(new URL(x).pathname + ': ' + s.slice(0, 330)));
      if (n === 1) { const h = new URL(p.url()).hostname.replace(/^www\./, ''); const w = [/faq|question|preguntas/i, /term|condition|polic|rules/i, /pric|rate|precio|tarif/i, /book|reserv/i, /room|stay|accom|coliving|co-living|habitac/i];
        const L = o.l.filter(([a]) => { try { return new URL(a).hostname.replace(/^www\./, '') === h && !/\.(pdf|jpg|png)|mailto|tel:|login|cart|privacy|cookie/i.test(a); } catch { return false; } });
        w.forEach(k => { const f = L.find(([a, t]) => (k.test(new URL(a).pathname) || k.test(t)) && !seen.has(a) && !todo.includes(a)); if (f) todo.push(f[0]); }); todo = todo.slice(0, u.includes('nomadico.io') ? 1 : 4); }
      await p.waitForTimeout(1500);
    }
  } catch (e) { out.push('error ' + String(e).slice(0, 100)); }
  await p.close(); console.log('RES HOME ' + u + ' pages ' + n + '\n' + [...new Set(out)].slice(0, 16).map(s => 'RES   ' + s.replace(/\n/g, ' ')).join('\n'));
}
await Promise.all([0, 1, 2, 3].map(async () => { while (Q.length) for (const u of Q.shift()) await read(u); }));
await b.close();
