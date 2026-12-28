// Read only: pictures of the "Try it for a week" mock-up on the real pages, with this branch's files. Nothing is sent.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b=await chromium.launch(), J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1];
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
for (const w of [1300,390]) for (const [n,u,ask] of [['list','bali',0],['month','spain-barcelona-haaus-born',1],['week','indonesia-bali-bustle-base',1]]) {
  const c=await b.newContext({viewport:{width:w,height:w<700?844:900},isMobile:w<700,hasTouch:w<700}), p=await c.newPage();
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  for (const x of ['coliving','coliving-dir']) await c.route(new RegExp('nomadmaps\\.io/'+x+'\\.js'), r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/'+x+'.js')}));
  // homes whose own site offers a week or nights, without naming a shortest stay
  const WK=/outpost-ubud|cove-(ayuna|chara|tevana)|blive/;
  await c.route(/rpc\/coliving_dir/, async r=>{ const x=await r.fetch(), j=await x.json(); j.homes.forEach(h=>{ if(WK.test(h.s)) h.wk=1; }); await r.fulfill({response:x,body:JSON.stringify(j)}); });
  await p.goto('https://www.nomadwise.io/coliving/'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6000);
  if(ask){ await p.evaluate(()=>document.querySelector('.nwc-key .nwv2-go').click()); await p.waitForTimeout(500); if(n==='week') await p.evaluate(()=>{const l=document.querySelector('.nwc-ov [name=l]');l.selectedIndex=1}); else { await p.evaluate(()=>{const t=document.querySelector('.nwc-ov [name=t]'); if(t){t.checked=true; const d=document.querySelector('.nwc-d'); d.scrollTop=d.scrollHeight;}}); } }
  else await p.evaluate(()=>{const cc=document.querySelectorAll('.nwl-card'); const e=document.querySelector('.nwl-flt');scrollTo(0,e.getBoundingClientRect().top+scrollY-(innerWidth<700?70:80))});
  await p.waitForTimeout(1500);
  console.log('RES',w,n,JSON.stringify(await p.evaluate(()=>({chips:[...document.querySelectorAll('.nwl-flt .nwl-chip')].map(e=>e.textContent),tags:document.querySelectorAll('.nwcd-wk').length,cards:document.querySelectorAll('.nwl-card').length,opts:[...document.querySelectorAll('.nwc-ov [name=l] option')].map(e=>e.textContent),tick:!!document.querySelector('.nwc-ov [name=t]'),stay:(document.querySelector('.nwc-ov small')||{}).textContent,over:document.documentElement.scrollWidth-innerWidth}))));
  await p.screenshot({path:`shots/${w}-${n}.jpg`,type:'jpeg',quality:72}); if(n==='list'){ await p.evaluate(()=>[...document.querySelectorAll('.nwl-flt .nwl-chip')].find(e=>/Week/.test(e.textContent)).click()); await p.waitForTimeout(1500); await p.evaluate(()=>{const e=document.querySelector('.nwl-flt');scrollTo(0,e.getBoundingClientRect().top+scrollY-(innerWidth<700?70:80))}); await p.waitForTimeout(1500); await p.screenshot({path:`shots/${w}-pressed.jpg`,type:'jpeg',quality:72}); console.log('RES pressed',await p.evaluate(()=>document.querySelector('.nwl-count').textContent)); } await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
