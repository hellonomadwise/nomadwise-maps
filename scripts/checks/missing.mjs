// Read only: spaces in a place page's own HTML that its drawn list leaves out.
import { chromium } from 'playwright';
import fs from 'fs';
const J=await (await fetch('https://nomadmaps.io/prices.js')).text(), KEY=/KEY = '([^']+)'/.exec(J)[1];
const SRC=fs.readFileSync('app/web/locations.js','utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+KEY+"'");
const b = await chromium.launch();
for (const u of process.env.ONLY.split(',')) for (let k=0;k<2;k++) {
  const c = await b.newContext({viewport:{width:1440,height:900}}), p = await c.newPage();
  await p.route(/posthog|google-analytics|googletagmanager|page_hit/, r=>r.abort());
  // WIDTHS=new: this branch's locations.js, arriving 5 s late, so the old script gets there first.
  if(process.env.WIDTHS==='new') await p.route(/nomadmaps\.io\/locations\.js/, async r=>{ await new Promise(y=>setTimeout(y,5000)); await r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:SRC}); });
  if(process.env.WIDTHS==='late') await p.route(/nomadmaps\.io\/locations\.js/, async r=>{ await new Promise(y=>setTimeout(y,5000)); await r.continue(); });
  let html=''; p.on('response', async r=>{ if(r.url().endsWith(u)&&!html) html=await r.text().catch(()=>''); });
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load'}); await p.waitForTimeout(9000);
  const inHtml=[...new Set([...html.matchAll(/card-wrapper[^>]*href="\/coworking\/([a-z0-9-]+)"|href="\/coworking\/([a-z0-9-]+)"[^>]*card-wrapper/g)].map(m=>m[1]||m[2]))];
  const r=await p.evaluate(()=>({cards:[...document.querySelectorAll('.nwl-card')].map(e=>e.getAttribute('href').split('/').pop()),nopic:document.querySelectorAll('.nwl-card .nwl-noph').length,area:(document.querySelector('.nwl-count')||{}).textContent,dom:[...new Set([...document.querySelectorAll('.w-dyn-item a.card-wrapper')].filter(e=>!e.closest('#nwl')).map(e=>(e.getAttribute('href')||'').split('/').pop()))]}));
  console.log('RES',u,k,'html',inHtml.length,'dom',r.dom.length,'cards',r.cards.length,'no photo',r.nopic,'missing',inHtml.filter(s=>!r.cards.includes(s)).join(','),'| not in dom',inHtml.filter(s=>!r.dom.includes(s)).join(','));
  await c.close();
}
await b.close();
