// Read only: how a Premium coliving home looks, on its page, in the lists and
// on the maps, with this branch's files. Premium is made up in the check.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch(), LIVE=process.env.WIDTHS==='live';
const J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1];
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
const PRE=(process.env.ONLY||'').split(','), OF={title:'10% off stays from three months',text:'For move-ins before 1 March.'};
const inject=j=>{ const go=o=>{ if(!o||typeof o!=='object') return; if(o.coliving&&o.coliving.rooms) Object.assign(o.coliving,{premium:true,offer:OF,near:null,site:'https://example.com/?utm_source=nomadwise',whatsapp:'34600000000',instagram:'https://www.instagram.com/example'});
  if(Array.isArray(o.homes)) o.homes.forEach(h=>{ if(PRE.some(s=>String(h.s||'')===s||String(h.u||'').endsWith('/'+s)||String(h.k||'')===s)) Object.assign(h,{pm:1,of:OF.title}); }); Object.values(o).forEach(go); }; go(j); return j; };
for (const on of LIVE?[0]:[1,0]) for (const w of [1440,390]) for (const u of ['/coliving/'+PRE[0],'/coliving/barcelona','/coliving','/region/barcelona']) {
  if(!on && !LIVE && u==='/coliving') continue;
  const c = await b.newContext({viewport:{width:w,height:w<700?844:1000},isMobile:w<700,hasTouch:w<700}), p = await c.newPage(), errs=[];
  p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)&&!/clientWidth/.test(t)) errs.push(t.slice(0,200))});
  await p.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  if(!LIVE) for (const n of ['coliving','coliving-dir','locations']) await p.route(new RegExp('nomadmaps\\.io/'+n+'\\.js'), r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/'+n+'.js')}));
  if(on) await p.route(/nomadmaps\.io\/data\/|supabase\.co\/rest\/v1\/rpc\/(coliving|place_prices|page_|listing)/, async r=>{ try{ const x=await r.fetch(); let t=await x.text(); try{ t=JSON.stringify(inject(JSON.parse(t))); }catch{} await r.fulfill({response:x,body:t}); }catch{ await r.abort().catch(()=>{}); } });
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'load',timeout:60000}).catch(()=>{}); await p.waitForTimeout(7000);
  const m=await p.evaluate(()=>({pick:!!document.querySelector('.nwv2-pick'),chips:[...document.querySelectorAll('.nwc-kind span')].map(e=>e.textContent),out:[...document.querySelectorAll('[data-out]')].map(e=>e.getAttribute('data-out')+' '+e.href+' '+Math.round(e.getBoundingClientRect().height)),offer:document.querySelectorAll('.nwc-of').length,near:document.querySelectorAll('.nwv2-nearby').length,ads:document.querySelectorAll('.listings-5th-col .w-dyn-list[data-advert-slot]:not(.is-hidden)').length,site:(document.querySelector('.nwv2-site')||{}).href,
    cards:document.querySelectorAll('.nwl-card').length,first:[...document.querySelectorAll('.nwl-card,.nwl-home')].filter(e=>/coliving/.test(e.getAttribute('href'))).slice(0,3).map(e=>e.getAttribute('href').split('/').pop()+(e.matches('.nwcd-pm,.pm')?'*':'')),pinpm:document.querySelectorAll('.nwl-lab.pm,.nwl-hpin.pm').length,pins:document.querySelectorAll('.nwl-lab,.nwl-hpin').length,over:document.documentElement.scrollWidth-innerWidth}));
  console.log('RES',LIVE?'live':on?'premium':'today',w,u,JSON.stringify(m),errs.join('|'));
  if(on){ if(u==='/region/barcelona') await p.evaluate(()=>{const e=document.querySelector('.nwl-homes');if(e)scrollTo(0,e.getBoundingClientRect().top+scrollY-150)}); else if(w<700&&u==='/coliving/'+PRE[0]) await p.evaluate(()=>{const e=document.querySelector('.nwc-kind');if(e)scrollTo(0,e.getBoundingClientRect().top+scrollY-120)}); else if(w<700) await p.evaluate(()=>{const e=document.querySelector('.nwl-card');if(e)scrollTo(0,e.getBoundingClientRect().top+scrollY-150)});
    await p.waitForTimeout(1500); await p.screenshot({path:`shots/${w}-${u.replace(/\W/g,'_')}.jpg`,type:'jpeg',quality:60}); }
  await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
