// Read only: what /coliving shows for a place without homes, on a computer and a phone.
// WIDTHS = new tests the file in this repository in place of the live one. ONLY = searches, comma separated.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots', { recursive: true });
const b = await chromium.launch(), NEW = /new/.test(process.env.WIDTHS || ''), Q = (process.env.ONLY || 'hanoi,danang,berlin,kenya,xyzq,lisbon').split(',');
let js = '';
if (NEW) { const t = await (await fetch('https://nomadmaps.io/coliving-dir.js')).text(), m = t.match(/SB = '([^']+)', SBK = '([^']+)'/); js = fs.readFileSync('app/web/coliving-dir.js', 'utf8').replace('__NW_SUPABASE_URL__', m[1]).replace('__NW_SUPABASE_KEY__', m[2]); }
for (const [w, h] of [[1280, 900], [390, 800]]) for (const path of ['/coliving', '/coliving/bali']) {
  const p = await b.newPage({ viewport: { width: w, height: h } }), er = []; p.on('pageerror', e => er.push(String(e).slice(0, 120)));
  await p.route(/posthog/, r => r.abort());
  if (NEW) await p.route(/coliving-dir\.js/, r => r.fulfill({ contentType: 'application/javascript', body: js }));
  await p.goto('https://www.nomadwise.io' + path, { waitUntil: 'load' }); await p.waitForSelector('#nwcd-q', { timeout: 20000 }); await p.waitForTimeout(2500);
  for (const q of Q) {
    await p.fill('#nwcd-q', ''); await p.fill('#nwcd-q', q); await p.waitForTimeout(2500);
    console.log('RES', w, path, q, '=>', await p.evaluate(() => { const g = document.getElementById('nwcd-grid'), n = g.querySelector('.nwl-none'); return (n ? n.innerText.replace(/\s*\n\s*/g, ' / ') : 'LIST') + ' | ' + [...g.querySelectorAll('.nwl-name')].slice(0, 6).map(x => x.textContent).join(', ') + ' | pins ' + document.querySelectorAll('#nwcd-map .leaflet-marker-icon').length + ' | over ' + (document.documentElement.scrollWidth - innerWidth); }));
    if (q === Q[0] && path === '/coliving') { const y = await p.evaluate(() => document.getElementById('nwcd-grid').getBoundingClientRect().top + scrollY - 260); await p.evaluate(y => scrollTo(0, y), y); await p.waitForTimeout(2000); await p.screenshot({ path: `shots/near${w}.jpg`, type: 'jpeg', quality: 60 }); }
  }
  await p.click('.nwl-none .nwl-clear').catch(() => {}); await p.waitForTimeout(800);
  console.log('RES', w, path, 'cleared', await p.evaluate(() => document.getElementById('nwcd-count').innerText), er.join(' ~ ')); await p.close();
}
for (const x of fs.readdirSync('shots')) { const t = fs.readFileSync('shots/' + x).toString('base64'); for (let i = 0; i < t.length; i += 4000) console.log('PIC ' + x.replace('.jpg', '') + ' ' + t.slice(i, i + 4000) + ' '); }
await b.close();
