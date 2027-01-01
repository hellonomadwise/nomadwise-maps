// Read only: /coliving/costs on a phone and a computer, its links, and the links to it.
import { chromium } from 'playwright';
const b = await chromium.launch(), W = 'https://www.nomadwise.io';
const raw = await (await fetch(W + '/coliving/costs')).text();
console.log('RES RAW', /half at or below/.test(raw), (raw.match(/<title>[^<]*/) || [])[0], (raw.match(/rel="canonical"[^>]*|<link[^>]*canonical[^>]*/) || [])[0], /noindex/.test(raw));
let to = [];
for (const w of [390, 1440]) {
  const p = await b.newPage({ viewport: { width: w, height: 900 } }); p.on('pageerror', e => console.log('RES ERR', w, e.message.slice(0, 150)));
  await p.goto(W + '/coliving/costs', { waitUntil: 'load' }); await p.waitForTimeout(5000);
  const o = await p.evaluate(() => ({ sw: document.documentElement.scrollWidth, h1: [...document.querySelectorAll('h1')].map(x => x.textContent), tables: document.querySelectorAll('.nwcc table').length, rows: document.querySelectorAll('.nwcc tbody tr').length, stats: document.querySelectorAll('.nwcc-st>div').length, bars: document.querySelectorAll('.nwcc-bars>div').length, btn: getComputedStyle(document.querySelector('#nwcc-go a')).color, links: [...document.querySelectorAll('.nwcc a')].map(a => a.href) }));
  to = o.links; delete o.links; console.log('RES PAGE', w, JSON.stringify(o));
  if (process.env.PICS) { const j = (await p.screenshot({ fullPage: true, type: 'jpeg', quality: 35 })).toString('base64'); for (let i = 0; i < j.length; i += 4000) console.log('RES PIC' + w + ' ' + j.slice(i, i + 4000)); }
  await p.evaluate(() => { navigator.clipboard.writeText = () => Promise.reject(); }).catch(() => {}); await p.click('#nwcc-use button'); await p.waitForTimeout(300); console.log('RES COPY', await p.textContent('#nwcc-use button'));
  for (const u of ['/coliving', '/coliving/spain']) { await p.goto(W + u, { waitUntil: 'load' }); await p.waitForTimeout(5000); console.log('RES FROM', w, u, await p.evaluate(() => [...document.querySelectorAll('a[href="/coliving/costs"]')].map(a => a.textContent + ' ' + Math.round(a.getBoundingClientRect().width)).join(';') + ' sw ' + document.documentElement.scrollWidth)); }
  await p.close();
}
for (const u of [...new Set(to)]) { const r = await fetch(u); if (r.status !== 200) console.log('RES BAD', u, r.status); }
console.log('RES LINKS', new Set(to).size); await b.close();
