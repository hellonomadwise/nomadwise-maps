// Read only: the two-screen coliving request form with this branch's files, or the live ones (WIDTHS=live). Nothing is sent.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b=await chromium.launch(), J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1];
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
for (const [w,h] of [[1300,640],[375,667]]) for (const u of process.env.ONLY.split(',')) {
  const c=await b.newContext({viewport:{width:w,height:h},isMobile:w<700,hasTouch:w<700}), p=await c.newPage(), errs=[];
  p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)&&!/clientWidth/.test(t)) errs.push(t.slice(0,200))});
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  await c.route(/.*/, r=>{const q=r.request(); return q.method()==='POST'&&!/rpc\/(coliving_|page_|place_)/.test(q.url())?r.abort():r.fallback()});
  if (process.env.WIDTHS!=='live') await c.route(/nomadmaps\.io\/coliving\.js/, r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('app/web/coliving.js')}));
  await p.goto('https://www.nomadwise.io/coliving/'+u,{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6000);
  const look=()=>p.evaluate(()=>{const d=document.querySelector('.nwc-d'),r=d.getBoundingClientRect();return {h:d.querySelector('h2').textContent,err:d.querySelector('.nwc-e').textContent,chips:[...d.querySelectorAll('.nwc-ch label')].filter(e=>e.offsetParent).map(e=>e.textContent),sum:d.querySelector('.nwc-sum b').textContent+' | '+d.querySelector('.nwc-sum i').textContent,size:Math.round(r.width)+'x'+Math.round(r.height),tall:d.scrollHeight+'/'+d.clientHeight,focus:document.activeElement.name||document.activeElement.tagName,over:document.documentElement.scrollWidth-innerWidth}});
  const n=u.split('-').pop(), shot=x=>p.screenshot({path:`shots/${w}-${n}-${x}.jpg`,type:'jpeg',quality:72});
  await p.evaluate(()=>document.querySelector('.nwc-key .nwv2-go').click()); await p.waitForTimeout(500);
  const go=p.locator('.nwc-ov .nwv2-go'); await go.click(); console.log('RES',w,n,'none picked',JSON.stringify(await look()));
  await p.locator('.nwc-ch input[name=d]').nth(1).click(); await go.click(); console.log('RES  month only:',(await look()).err);
  await p.locator('.nwc-ch input[name=l]').nth(w>700?0:3).click(); await shot('1'); await go.click(); await p.waitForTimeout(300); await shot('2'); console.log('RES  two',JSON.stringify(await look()));
  await go.click(); console.log('RES  no name:',(await look()).err); await p.locator('.nwc-sum button').click(); console.log('RES  change:',(await look()).h,await p.evaluate(()=>document.querySelector('.nwc-ov form').elements.d.value));
  await go.click(); await p.locator('.nwc-addm').click(); await p.waitForTimeout(200); await shot('3'); await p.keyboard.press('Escape'); console.log('RES  closed',await p.evaluate(()=>!document.querySelector('.nwc-ov')),errs.join('|')); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
