// Read only. From /coworking-global, press each region as a visitor does: is the old layout ever on screen?
import { chromium } from 'playwright';
const b=await chromium.launch(), c=await b.newContext({viewport:{width:1440,height:900}}), p=await c.newPage();
await p.route(/posthog|page_hit|google-analytics/,r=>r.abort());
await p.addInitScript(()=>{ window.R={old:0,nw:0}; const vis=e=>{for(;e&&e.nodeType===1;e=e.parentNode){const c=getComputedStyle(e);if(c.display==='none'||c.visibility==='hidden'||+c.opacity<.3)return 0}return 1}; const t=()=>{ const n=document.querySelector('#nwl'), h=document.querySelector('h1'), now=Math.round(performance.now()); if(h&&vis(h)){ if(!n) R.old=R.old||now; else if(!R.nw) R.nw=now; } if(!R.nw) requestAnimationFrame(t)}; requestAnimationFrame(t); });
await p.goto('https://www.nomadwise.io/coworking-global',{waitUntil:'domcontentloaded'}); await p.waitForTimeout(4000);
const L=await p.evaluate(()=>[...new Set([...document.querySelectorAll('a[href*="/region/"],a[href*="/country/"]')].filter(a=>a.offsetWidth).map(a=>a.getAttribute('href')))]);
console.log('RES links',L.length);
let bad=[],T=[];
for (const h of L.slice(0,30)) { await p.goto('https://www.nomadwise.io/coworking-global',{waitUntil:'domcontentloaded'}); await p.waitForTimeout(900);
  const done=p.waitForURL(u=>/\/(region|country)\//.test(u.href),{waitUntil:'commit',timeout:15000}); await p.evaluate(h=>[...document.querySelectorAll('a')].find(a=>a.getAttribute('href')===h&&a.offsetWidth).click(),h); await done.catch(()=>{}); await p.waitForTimeout(3500);
  const r=await p.evaluate(()=>window.R).catch(()=>({})); T.push(r.nw); if(r.old||!r.nw) bad.push(h+' '+JSON.stringify(r)); }
console.log('RES checked',T.length,'new page shown at (ms)',T.join(' '),'| old layout seen on:',bad.join('; ')||'none');
await b.close();
