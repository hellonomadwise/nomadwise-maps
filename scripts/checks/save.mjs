// Read only: saving coliving homes, with this branch's files or the live ones (WIDTHS=live). Nothing is sent.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b=await chromium.launch(), J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1], LIVE=process.env.WIDTHS==='live';
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
const [LIST,PREM]=(process.env.ONLY||'barcelona').split(',');
for (const [w,h] of [[1300,700],[375,667]]) {
  const c=await b.newContext({viewport:{width:w,height:h},isMobile:w<700,hasTouch:w<700}), p=await c.newPage(), errs=[];
  p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)&&!/clientWidth/.test(t)) errs.push(t.slice(0,200))});
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  if(!LIVE) for(const n of ['coliving','coliving-dir','coliving-save']) await c.route(u=>u.hostname==='nomadmaps.io'&&u.pathname==='/'+n+'.js', r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/'+n+'.js')}));
  const shot=x=>p.screenshot({path:`shots/${w}-${x}.jpg`,type:'jpeg',quality:72}), say=(...a)=>console.log('RES',w,...a);
  await p.goto('https://www.nomadwise.io/coliving/'+LIST,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6000);
  const st=()=>p.evaluate(()=>({url:location.pathname,cards:document.querySelectorAll('.nwl-card[data-h]').length,hearts:document.querySelectorAll('.nws-h').length,on:document.querySelectorAll('.nws-h.on').length,chip:(document.querySelector('.nws-c')||{}).textContent||'',kept:localStorage.getItem('nw_saved_homes'),over:document.documentElement.scrollWidth-innerWidth}));
  say('before',JSON.stringify(await st()));
  for(const i of [0,1,2]) { await p.locator('.nws-h').nth(i).click(); await p.waitForTimeout(250); if(!i) await shot('0note'); }
  say('three saved',JSON.stringify(await st()));
  await p.evaluate(()=>scrollTo(0,0)); await p.waitForTimeout(6200); await shot('1list');
  await p.locator('.nwl-chip').first().click(); await p.waitForTimeout(300); say('after a filter',JSON.stringify(await st())); await p.locator('.nwl-chip').first().click();
  const slug=JSON.parse((await st()).kept)[0];
  await p.locator('.nwl-flt .nws-open').click(); await p.waitForTimeout(3000); await shot('2side');
  say('side',await p.evaluate(()=>{const d=document.querySelector('.nws-d'),r=d.getBoundingClientRect(),i=d.querySelector('.nws-in');return JSON.stringify({top:Math.round(r.top)+' header '+Math.round((document.elementFromPoint(r.left+30,r.top+20)||d).closest('.nws-ov')?0:1),size:Math.round(r.width)+'x'+Math.round(r.height),scroll:i.scrollWidth+'/'+i.clientWidth+' '+i.scrollHeight+'/'+i.clientHeight,text:i.innerText.replace(/\s+/g,' ').slice(0,420)})}));
  await p.locator('.nws-rm').nth(2).click(); await p.waitForTimeout(200); say('one removed',await p.evaluate(()=>document.querySelector('.nws-d h2').textContent),JSON.stringify(await st()));
  await p.keyboard.press('Escape'); say('closed',await p.evaluate(()=>!document.querySelector('.nws-ov')));
  await p.goto('https://www.nomadwise.io/coliving/'+slug,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6500);
  const bt=()=>p.evaluate(()=>[document.querySelector('.nws-b').innerText,document.querySelector('.nws-b').className,(e=>e&&e.offsetParent?e.innerText:'(no link)')(document.querySelector('.nws-l'))].join(' | '));
  say('home',slug,await bt()); await p.evaluate(()=>document.querySelector('.nws-b').scrollIntoView({block:'center'})); await p.waitForTimeout(400); await shot('3home');
  await p.evaluate(()=>document.querySelector('.nws-b').click()); say('unsaved',await bt()); await p.evaluate(()=>document.querySelector('.nws-b').click()); say('saved again',await bt());
  await p.evaluate(()=>document.querySelector('.nws-l').click()); await p.waitForTimeout(2500); await p.locator('.nws-go').last().click(); await p.waitForTimeout(800);
  say('ask from saved',await p.evaluate(()=>JSON.stringify([location.pathname+location.hash,!!document.querySelector('.nws-ov'),(document.querySelector('.nwc-d h2')||{}).textContent]))); await p.keyboard.press('Escape');
  await p.evaluate(()=>document.querySelector('.nws-l').click()); await p.waitForTimeout(2500); await p.locator('.nws-go').first().click(); await p.waitForTimeout(8000); say('ask other home',await p.evaluate(()=>JSON.stringify([location.pathname+location.hash,(document.querySelector('.nwc-d h2')||{}).textContent])));
  if(PREM){ await p.goto('https://www.nomadwise.io/coliving/'+PREM,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6500); say('premium',await bt()); }
  say('errors',errs.join('|')||'none'); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
