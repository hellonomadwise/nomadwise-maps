// Read only: "also send your request to these homes" on a coliving home, with this branch's files. Every form
// send is caught here and answered, so nothing reaches Webflow, a home or the database.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch(), LIVE=process.env.WIDTHS==='live';
const J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1];
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
for (const w of [1300,390]) for (const u of process.env.ONLY.split(',')) for (const failOne of w>700?[0,1]:[0]) {
  const c = await b.newContext({viewport:{width:w,height:w<700?844:900},isMobile:w<700,hasTouch:w<700}), p = await c.newPage(), sent=[], errs=[], other=[];
  p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)&&!/clientWidth/.test(t)) errs.push(t.slice(0,200))});
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  await c.route(/.*/, r=>{ const q=r.request(); if(q.method()==='GET'||q.method()==='OPTIONS'||/rpc\/(coliving_|page_|place_)/.test(q.url())) return r.fallback(); if(/webflow\.com|\/form\//.test(q.url())){ const d=new URLSearchParams(q.postData()||''); sent.push([...d].filter(([k])=>/^fields/.test(k)).map(([k,v])=>k.slice(7,-1)+'='+v.replace(/\n/g,' / ')).join(' ; ')); return r.fulfill({status:failOne&&sent.length===2?500:200,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:'{"msg":"ok","code":200}'}); } other.push(q.url().split('/').pop().slice(0,40)); return r.abort(); });
  if(!LIVE) for (const n of ['coliving','prices']) await c.route(new RegExp('nomadmaps\\.io/'+n+'\\.js'), r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/'+n+'.js')}));
  await p.goto('https://www.nomadwise.io/coliving/'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(5000);
  await p.evaluate(()=>[...document.querySelectorAll('.nwc-key .nwv2-go')][0].click()); 
  await p.evaluate(()=>{const F=document.querySelector('.nwc-ov form').elements,g=document.querySelector('.nwc-ov form .nwv2-go');g.click();window.__e1=document.querySelector('.nwc-e').textContent;F.d[1].click();const w=[...F.l].find(o=>/shorter stay/.test(o.value))||F.l[0];w.click();g.click();F.n.value='Ana Test';F.e.value='ana@example.com';document.querySelector('.nwc-addm').click();F.m.value='I work UK hours.';g.click()});
  await p.waitForTimeout(6000);
  const look=()=>p.evaluate(()=>({h:(document.querySelector('.nwc-ov h2')||{}).textContent,al:(document.querySelector('.nwc-al h3')||{}).textContent,cards:[...document.querySelectorAll('.nwc-alc')].map(e=>e.querySelector('.nwc-alt').innerText.replace(/\n/g,' ; ')+(e.getAttribute('aria-checked')==='true'?' [x]':'')),btn:[...document.querySelectorAll('.nwc-alf button')].map(e=>e.textContent),tall:document.querySelector('.nwc-d')&&document.querySelector('.nwc-d').scrollHeight+'/'+document.querySelector('.nwc-d').clientHeight,over:document.documentElement.scrollWidth-innerWidth}));
  console.log('RES',w,u,failOne?'(second fails)':'',JSON.stringify(await look()));
  await p.screenshot({path:`shots/${w}-${u.split('-').pop()}-${failOne}a.jpg`,type:'jpeg',quality:60});
  await p.evaluate(()=>document.querySelectorAll('.nwc-alc').forEach((e,i)=>{ if(i<2) document.querySelectorAll('.nwc-alc')[i].click(); })); await p.waitForTimeout(400);
  await p.screenshot({path:`shots/${w}-${u.split('-').pop()}-${failOne}b.jpg`,type:'jpeg',quality:60});
  await p.evaluate(()=>{const g=document.querySelector('[data-go]'); if(g) g.click()}); for(let i=0;i<70;i++){ await p.waitForTimeout(1000); if(await p.evaluate(()=>!document.querySelector('.nwc-alf [disabled]'))) break; }
  const z=await look(); console.log('RES   after',JSON.stringify([z.al,z.cards,z.btn]),'SENT',JSON.stringify(sent),'other posts',[...new Set(other)].join(','),errs.join('|'));
  await p.screenshot({path:`shots/${w}-${u.split('-').pop()}-${failOne}c.jpg`,type:'jpeg',quality:60}); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
