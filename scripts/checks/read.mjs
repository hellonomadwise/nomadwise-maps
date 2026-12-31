// Read only: the words and pictures of a public page that needs a browser to draw itself.
// ONLY = addresses, comma separated. Nothing is clicked, filled in or sent.
import { chromium } from 'playwright';
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) {
  const p = await b.newPage({ viewport: { width: 1300, height: 1400 } });
  try {
    const r = await p.goto(u, { waitUntil: 'load', timeout: 60000 }); await p.waitForTimeout(7000);
    for (let i = 0; i < 8; i++) { await p.mouse.wheel(0, 1300); await p.waitForTimeout(500); }
    const o = await p.evaluate(() => ({ t: document.body.innerText.replace(/\s*\n\s*/g, ' | '), l: [...new Set([...document.links].map(a => a.href))].filter(x => !/facebook|instagram|tiktok|linkedin|youtube|spotify/.test(x)), i: [...new Set([...document.images].filter(x => x.naturalWidth > 300).map(x => x.currentSrc))] }));
    console.log('RES READ', u, r.status(), o.t.length); for (let i = 0; i < Math.min(o.t.length, 24000); i += 1500) console.log('RES T ' + o.t.slice(i, i + 1500));
    console.log('RES L ' + o.l.join(' ').slice(0, 30000)); console.log('RES I ' + o.i.join(" ").slice(0, 12000));
  } catch (e) { console.log('RES STOP', u, String(e).slice(0, 150)); }
  await p.close();
}
await b.close();
