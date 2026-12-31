// Read only: the kitchen facts, with this branch's files or the live ones (WIDTHS=live).
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b=await chromium.launch(), J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1], LIVE=process.env.WIDTHS==='live';
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
for (const [w,h] of [[1300,700],[375,667]]) {
  const c=await b.newContext({viewport:{width:w,height:h},isMobile:w<700,hasTouch:w<700}), p=await c.newPage(), errs=[];
  p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)&&!/clientWidth/.test(t)) errs.push(t.slice(0,200))});
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  if(!LIVE) for(const n of ['coliving','coliving-dir','coliving-save']) await c.route(u=>u.hostname==='nomadmaps.io'&&u.pathname==='/'+n+'.js', r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/'+n+'.js')}));
  await c.addInitScript(()=>{try{localStorage.setItem('nw_saved_homes','["indonesia-bali-aralea-coliving","indonesia-bali-bali-bustle-kuta","indonesia-bali-tanaga-coliving"]')}catch(e){}});
  const go=async u=>{await p.goto('https://www.nomadwise.io/coliving'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6500)}, shot=x=>p.screenshot({path:`shots/${w}-${x}.jpg`,type:'jpeg',quality:74}), say=(...a)=>console.log('RES',w,...a);
  const L=()=>p.evaluate(()=>JSON.stringify({count:document.querySelector('#nwcd-count').innerText,chips:[...document.querySelectorAll('#nwcd-chips button')].map(e=>e.innerText).join('|'),notes:[...document.querySelectorAll('.nwcd-no')].map(e=>e.closest('.nwl-card').dataset.h.split('-').slice(2).join('-')+': '+e.innerText),over:document.documentElement.scrollWidth-innerWidth}));
  await go('/bali'); say('bali',await L()); await p.evaluate(()=>document.querySelector('.nwcd-no').scrollIntoView({block:'center'})); await p.waitForTimeout(700); await shot('1list');
  await p.evaluate(()=>document.querySelector('[data-k=kitchen]').click()); await p.waitForTimeout(400); say('filtered',await L());
  await p.evaluate(()=>document.querySelector('.nws-open').click()); await p.waitForTimeout(2500); await shot('2side'); say('side',await p.evaluate(()=>[...document.querySelectorAll('.nws-in tbody tr')].find(r=>/Kitchen/.test(r.innerText)).innerText.replace(/\s+/g,' ')));
  await go(''); say('front',await L()); await go('/barcelona'); say('barcelona',(await L()).slice(0,160));
  for(const s of ['indonesia-bali-aralea-coliving','france-paris-zoku-paris','spain-valencia-savi-coliving']) { await go('/'+s); say(s,await p.evaluate(()=>document.querySelector('.nwc-tags').innerText.replace(/\s*\n\s*/g,' | '))); if(!/savi/.test(s)){await p.evaluate(()=>document.querySelector('.nwc-tags').scrollIntoView({block:'center'})); await p.waitForTimeout(300); await shot(s.split('-').slice(-2).join('-'));} }
  say('errors',errs.join('|')||'none'); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
