// Read only: the words around lengths of stay on one page per address. One visit each, with a pause.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } });
  try {
    const r = await p.goto('https://' + u, { waitUntil: 'domcontentloaded', timeout: 40000 }); await p.waitForTimeout(5000); for (let i = 0; i < 6; i++) { await p.mouse.wheel(0, 1500); await p.waitForTimeout(300); }
    if (r.status() > 399) { console.log('RES HOME', u, 'STOP', r.status()); continue; }
    const t = await p.evaluate(() => { document.querySelectorAll('script,style,noscript').forEach(e => e.remove()); return document.body.textContent.replace(/\s+/g, ' '); });
    const out = [], rx = /how long can|minimum stay|min\.? stay|stay requirement|least 3 months|\b(\d+|one|two|three|a|una?|uma) ?\+? ?-?(night|day|week|noche|noite|semana|d[ií]a)s?\b|per night|nightly|weekly|short[- ]?(term|stay)|estancia|m[ií]nim/ig; let m, last = -400;
    while ((m = rx.exec(t)) && out.length < 9) if (m.index - last > 220) { last = m.index; out.push(t.slice(Math.max(0, m.index - 70), m.index + 210)); }
    console.log('RES HOME', u, t.length); out.forEach(s => console.log('RES   ' + s));
  } catch (e) { console.log('RES HOME', u, String(e).slice(0, 90)); }
  await p.close(); await new Promise(y => setTimeout(y, 800));
}
await b.close();
