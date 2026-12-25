// Mock-ups for city and area pages with no spaces (25 Dec 2026). Reads
// photos from the live site, draws pictures, changes nothing.
import { chromium } from 'playwright';
import fs from 'fs';
fs.mkdirSync('shots', { recursive: true });
const photo = async u => { try { const t = await (await fetch('https://www.nomadwise.io' + u)).text();
  const m = t.match(/property="og:image"[^>]*content="([^"]+)"/) || t.match(/content="([^"]+)"[^>]*property="og:image"/); return m ? m[1].replace(/&amp;/g, '&') : ''; } catch (e) { return ''; } };
const C = {
  bali: ['Bali', 'Indonesia', '37 coworking spaces, 132 cafes', '/coworking/indonesia-bali-hub', 169, -8.5, 115.2],
  bkk: ['Bangkok', 'Thailand', '35 coworking spaces, 56 cafes', '/coworking/thailand-bangkok-linuxx-serviced-offices-emporium', 91, 13.75, 100.5],
  cnx: ['Chiang Mai', 'Thailand', '19 coworking spaces, 38 cafes', '/coworking/buri-siri-cafe-coworking-space', 57, 18.79, 98.98],
  tpe: ['Taipei City', 'Taiwan', '20 coworking spaces', '/coworking/taiwan-taipei-city-the-singularity-co-working-space', 20, 25.03, 121.56],
  bog: ['Bogota', 'Colombia', '13 coworking spaces', '/coworking/colombia-bogota-wework-chico-norte', 13, 4.71, -74.07],
  mde: ['Medellin', 'Colombia', '12 coworking spaces', '/coworking/colombia-medellin-semilla-cafe-coworking-laureles', 12, 6.24, -75.58],
  uio: ['Quito', 'Ecuador', '1 coworking space, 2 cafes', '/coworking/ecuador-quinto-play-house', 3, -0.18, -78.47] };
for (const k in C) C[k].pic = await photo(C[k][3]);
const H = {
  osaka: { n: 'THE-IF', w: 'Shimogyo, Kyoto', l1: 'Minimum stay 30 days', l2: 'About 45 km from Osaka', pic: await photo('/coliving/japan-kyoto-the-if') },
  ba: { n: 'Nomadico Buenos Aires', w: 'Palermo, Buenos Aires', l1: 'Minimum stay 7 days', l2: '12 bedrooms', price: 'From <b>US$875</b> for 4 weeks', pic: 'https://xclqfbuwrijpwtgbvrim.supabase.co/storage/v1/object/public/web-photos/nomadico-buenos-aires-b5c860d667.webp' } };
console.log('RES photos', Object.entries(C).map(([k, v]) => k + ':' + !!v.pic).join(' '), !!H.osaka.pic);
const css = `*{box-sizing:border-box}body{margin:0;font:400 15px/1.5 Roboto,Arial,sans-serif;color:#2C2C2C;background:#fff}
.in{max-width:1200px;margin:0 auto;padding:0 24px}.hd{height:60px;border-bottom:1px solid #EFF0F2}.hd .in{height:60px;display:flex;align-items:center;justify-content:space-between}
.lg{font-weight:700;color:#FF444F}.mn{display:flex;gap:32px;font-weight:500}.mn i{font-style:normal;color:#FF444F}
.top{background:linear-gradient(#fff,#FAFAFA);padding:22px 0 26px}.bc{font-size:13px;color:#5B6470;margin-bottom:22px}.bc b{color:#2C2C2C;font-weight:500}
h1{font-size:34px;line-height:1.2;margin:0 0 4px}.sub{color:#5B6470}
.nt{margin:24px 0;padding:14px 16px;border:1px solid #FFE0E3;border-radius:8px;background:#FFF1F2}.nt b{font-weight:600}
h2{font-size:21px;line-height:1.3;margin:0 0 14px}.g{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:20px;margin-bottom:32px}
.c{border:1px solid #E3E5E8;border-radius:8px;padding:12px;background:#fff}.c img,.w img{width:100%;height:170px;object-fit:cover;border-radius:8px;display:block;background:#EEF0F2}
.c small{display:block;color:#5B6470;font-size:13px;margin-top:10px}.c h3,.w h3{font-size:17px;line-height:1.35;margin:2px 0 4px;font-weight:600}.c p,.w p{margin:0;font-size:14px;color:#2C2C2C}
.r{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:20px;margin-bottom:32px}
.w{border:1px solid #E3E5E8;border-radius:8px;padding:12px;display:grid;grid-template-columns:220px minmax(0,1fr);gap:16px;align-items:center}.w small{color:#5B6470;font-size:13px}.w p{margin-bottom:3px}
.o{border:1px solid #E3E5E8;border-radius:8px;padding:20px;display:flex;flex-direction:column;justify-content:center;align-items:flex-start}.o h3{margin:0 0 4px;font-size:17px;font-weight:600}.o p{margin:0 0 14px;color:#5B6470}
.b{background:#fff;border:1px solid #D9DCE0;border-radius:8px;padding:10px 16px;font-weight:500;font-size:15px}
.ad{border:1px dashed #C9CED4;border-radius:8px;color:#5B6470;display:flex;align-items:center;justify-content:center;height:120px;margin-bottom:40px;font-size:14px}
.sp{display:grid;grid-template-columns:660px minmax(0,1fr);gap:24px;margin-bottom:32px}.sp .g{grid-template-columns:repeat(2,minmax(0,1fr));margin:0}#map{border:1px solid #E3E5E8;border-radius:8px;min-height:520px}
.pn{background:#fff;border:2px solid #2C2C2C;border-radius:50%;width:38px;height:38px;display:flex;align-items:center;justify-content:center;font:600 13px Roboto,Arial}.pn.me{background:#FF444F;border-color:#fff;color:#fff;border-radius:8px;width:auto;padding:0 10px;height:28px}
@media(max-width:600px){.in{padding:0 16px}.mn{display:none}.top{padding:14px 0 16px}.bc{margin-bottom:10px}h1{font-size:23px}.sub{font-size:14px}.nt{margin:14px 0 18px}h2{font-size:18px;margin-bottom:10px}
.g,.sp .g{grid-template-columns:repeat(2,minmax(0,1fr));gap:12px;margin-bottom:22px}.c{padding:8px}.c img{height:96px}.c small{font-size:12px;margin-top:8px}.c h3{font-size:15px;margin:0 0 2px}.c p{font-size:12.5px;line-height:1.4}
.r{grid-template-columns:minmax(0,1fr);gap:14px}.w{grid-template-columns:112px minmax(0,1fr);gap:12px}.w img{height:112px}.w h3{font-size:16px}.w p{font-size:13px}.sp{display:block}#map{min-height:0;height:190px;margin-bottom:16px}}`;
const card = k => `<a class="c"><img src="${C[k].pic}"><small>${C[k][1]}</small><h3>${C[k][0]}</h3><p>${C[k][2]}</p></a>`;
const P = { osaka: { c: ['Japan', 'Osaka'], h1: 'Cafes &amp; Coworking Spaces in Osaka, Japan', n: 'Osaka', part: 'Asia', k: ['bali', 'bkk', 'cnx', 'tpe'], hh: 'Coliving near Osaka', ll: [34.69, 135.5], z: 3, ctr: [14, 117] },
  ba: { c: ['Argentina', 'Buenos Aires', 'Palermo'], h1: 'Cafes &amp; Coworking Spaces in Palermo, Buenos Aires', n: 'Palermo', part: 'South America', k: ['bog', 'mde', 'uio'], hh: 'Coliving in Palermo', first: 1 } };
const page = (id, v) => { const p = P[id], h = H[id];
  const home = `<div class="r"><div><h2>${p.hh}</h2><a class="w"><img src="${h.pic}"><div><small>Coliving · ${h.w}</small><h3>${h.n}</h3><p>${h.l1}</p><p>${h.l2}</p>${h.price ? `<p>${h.price}</p>` : ''}</div></a></div>
   <div style="display:flex;flex-direction:column"><h2>Run a space in ${p.n}?</h2><div class="o" style="flex:1"><h3>Be the first one listed here</h3><p>It's free, and takes a few minutes.</p><span class="b">List your space</span></div></div></div>`;
  const cities = `<h2>Popular places to work in ${p.part}</h2>` + (v === 'B' ? `<div class="sp"><div class="g">${p.k.map(card).join('')}</div><div id="map"></div></div>` : `<div class="g"${p.k.length === 3 ? ' style="grid-template-columns:repeat(3,minmax(0,1fr))"' : ''}>${p.k.map(card).join('')}</div>`);
  return `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css"><script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script><style>${css}</style>
  <div class="hd"><div class="in"><span class="lg">nomadwise.io</span><div class="mn"><i>Coworking</i><span>Coliving</span><span>eSIMs</span><span>Insurance</span><span>VPNs</span><span>Deals</span><span>Blog</span></div></div></div>
  <div class="top"><div class="in"><div class="bc">${p.c.slice(0, -1).join(' &nbsp;›&nbsp; ')} &nbsp;›&nbsp; <b>${p.c.at(-1)}</b></div><h1>${p.h1}</h1><div class="sub">Find exactly what you need to boost your productivity.</div></div></div>
  <div class="in"><div class="nt"><b>No spaces listed in ${p.n} yet.</b> ${p.first ? 'There is a coliving home here, and these are the places in South America with the most to choose from.' : 'These are the places in Asia with the most to choose from.'}</div>
  ${p.first ? home + cities : cities + home}<div class="ad">The banner on this page now stays here</div></div>
  ${v === 'B' ? `<script>const m=L.map('map',{zoomControl:false,attributionControl:true}).setView(${JSON.stringify(p.ctr)},innerWidth<600?2:3);L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{attribution:'© OpenStreetMap'}).addTo(m);
  ${p.k.map(k => `L.marker([${C[k][5]},${C[k][6]}],{icon:L.divIcon({className:'',iconSize:[38,38],html:'<div class="pn">${C[k][4]}</div>'})}).addTo(m)`).join(';')};L.marker(${JSON.stringify(p.ll)},{icon:L.divIcon({className:'',iconSize:[64,28],html:'<div class="pn me">${p.n}</div>'})}).addTo(m)</script>` : ''}`; };
const b = await chromium.launch();
for (const [id, v, w] of [['osaka', 'A', 1440], ['osaka', 'B', 1440], ['ba', 'A', 1440], ['osaka', 'A', 375], ['osaka', 'B', 375]]) {
  const p = await b.newPage({ viewport: { width: w, height: 800 }, deviceScaleFactor: w === 375 ? 2 : 1.25 });
  await p.setContent(page(id, v), { waitUntil: 'networkidle' }); await p.waitForTimeout(2500);
  const n = `empty-${v}-${id}-${w}`; await p.screenshot({ path: `shots/${n}.jpg`, type: 'jpeg', quality: 80, fullPage: true });
  const t = fs.readFileSync(`shots/${n}.jpg`).toString('base64'); for (let i = 0; i < t.length; i += 4000) console.log(`PIC ${n} ${t.slice(i, i + 4000)}`);
}
await b.close();
