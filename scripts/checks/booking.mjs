// Read only: what a home's own booking page says about each room. ONLY =
// addresses, comma separated. It opens the page and prints the data answers the
// page itself loads (rooms, prices, photo addresses). Nothing is sent or booked.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } }), got = [];
  p.on('response', async r => { try { if (/json/.test(r.headers()['content-type'] || '')) got.push([r.request().method(), r.url(), r.status(), await r.text()]); } catch {} });
  try {
    const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(9000);
    for (let i = 0; i < 4; i++) { await p.mouse.wheel(0, 1300); await p.waitForTimeout(600); }
    const t = await p.evaluate(() => document.body.innerText.replace(/\s*\n\s*/g, ' | '));
    console.log('RES READ', u, r.status(), t.length); console.log('RES T ' + t.slice(0, 3000));
    for (const [m, x, s, d] of got) {
      console.log('RES J', m, x.slice(0, 300), s, d.length);
      if (!/room|image|photo|accommodation/i.test(d)) continue;
      for (let i = 0; i < Math.min(d.length, 90000); i += 3000) console.log('RES D ' + d.slice(i, i + 3000));
    }
  } catch (e) { console.log('RES STOP', u, String(e).slice(0, 150)); }
  await p.close();
}
await b.close();
