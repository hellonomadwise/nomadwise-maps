// Read only. What a visitor sees while a region, country or location page loads: is the old layout ever on screen?
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b = await chromium.launch();
const J=await (await fetch('https://nomadmaps.io/prices.js')).text(), key=/KEY = '([^']+)'/.exec(J)[1];
const f=n=>fs.readFileSync(n,'utf8').replace(/'__NW_SUPABASE_URL__'/g,"'https://xclqfbuwrijpwtgbvrim.supabase.co'").replace(/'__NW_SUPABASE_KEY__'/g,"'"+key+"'");
const ALL=(await (await fetch('https://nomadmaps.io/data/spaces.json')).json()).spaces;
const NET = { fast:[20,2.5e6,1], home:[60,7e5,1.5], slow:[120,3e5,3] };
const PICS=process.env.WIDTHS==='pics', NETS=process.env.ONLY.includes('slow')?['slow']:['home'];
for (const mode of (process.env.WIDTHS==='pics'?['new']:process.env.WIDTHS==='live'?['live','js']:['js','new'])) for (const net of NETS) for (const w of [1440,390]) for (const u of process.env.ONLY.split(',')) {
  const c = await b.newContext({viewport:{width:w,height:w<700?800:900}}), p = await c.newPage(); const s = await c.newCDPSession(p);
  await p.route(/posthog|google-analytics|googletagmanager|page_hit/, r=>r.abort());
  const errs=[]; p.on('pageerror',e=>{const t=String(e.stack||e); if(/nomadmaps/.test(t)) errs.push(t.slice(0,200))});
  if(mode!=='live'){ await p.route(/data\/places\//, r=>{const m=/(locations|region|country)-([a-z0-9-]+)\.json/.exec(r.request().url()),k={locations:'l',region:'g',country:'y'}[m[1]],l=ALL.filter(x=>x[k]===m[2]);r.fulfill({status:l.length?200:404,contentType:'application/json',headers:{'access-control-allow-origin':'*'},body:JSON.stringify({spaces:l})})}); await p.route(/nomadmaps\.io\/(crumb|locations)\.js/, r=>r.fulfill({contentType:'application/javascript',body:f('app/web/'+/(crumb|locations)\.js/.exec(r.request().url())[0])})); if(mode==='new') await p.route(/nomadwise(location|region|country)pre/, r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:f('webflow/placepre.js')})); }
  const [lat,bw,cpu]=NET[net]; await s.send('Network.enable'); await s.send('Network.emulateNetworkConditions',{offline:false,latency:lat,downloadThroughput:bw,uploadThroughput:bw/3}); await s.send('Emulation.setCPUThrottlingRate',{rate:cpu});
  await p.addInitScript(()=>{ window.LOG=[]; const vis=e=>{for(;e&&e.nodeType===1;e=e.parentNode){const c=getComputedStyle(e);if(c.display==='none'||c.visibility==='hidden'||+c.opacity<.3)return 0}return 1};
    const tick=()=>{ if(document.body){ const c0=document.querySelector('.nwl-card'); if(c0&&!document.documentElement.className.includes('nwl-pre')){const y=Math.round(c0.getBoundingClientRect().top)+'/'+Math.round(c0.getBoundingClientRect().width)+' '+(c0.getAttribute('href')||'').split('/').pop(); window.Y=window.Y||[]; if(Y[Y.length-1]!==y)Y.push(y)} const f=[...document.querySelectorAll('body>.w-form,body>section,body>div,body>main,body>.w-dyn-list')], h=innerHeight;
      const on=[]; for(const e of document.querySelectorAll('h1,h2,h3,.w-dyn-item img,.nwl-card,.nwl-chips,form,.w-dyn-item')){ const r=e.getBoundingClientRect(); if(r.width<20||r.height<10||r.top>h||r.bottom<60) continue; if(!vis(e)) continue; on.push(e.closest('.nwl,.nwl-root,[class*=nwl-],[class*=nwh]')?'new':'OLD:'+e.tagName+'.'+String(e.className).slice(0,24)); if(on.length>40)break; }
      const v=(document.documentElement.className.includes('nwl-pre')?'held ':'')+(document.documentElement.className.includes('nwl-on')?'drawn ':'')+[...new Set(on)].slice(0,4).join(',');
      if(!LOG.length||LOG[LOG.length-1][1]!==v) LOG.push([Math.round(performance.now()),v]); } requestAnimationFrame(tick)}; requestAnimationFrame(tick); });
  if (PICS && net==='home' && mode==='new') { const n=u.split('/').pop(); let i=0, go=true; (async()=>{ while(go&&i<12){ try{ await p.screenshot({path:`shots/${w}-${n}-${String(i).padStart(2,'0')}.jpg`,type:'jpeg',quality:35,timeout:3000}); }catch{} i++; await new Promise(r=>setTimeout(r,250)); } })(); }
  await p.goto('https://www.nomadwise.io'+u,{waitUntil:'domcontentloaded',timeout:40000}).catch(()=>{}); await p.waitForTimeout(+(process.env.ONLY.includes('wait')?14000:7000));
  const L=await p.evaluate(()=>window.LOG), old=L.findIndex(x=>/OLD/.test(x[1])), nw=L.find(x=>/new/.test(x[1]));
  const st=await p.evaluate(()=>{const c=[...document.querySelectorAll('.nwl-card')];return {firstcard:window.Y,cards:c.length,first:c.slice(0,24).map(x=>(x.getAttribute('href')||'').split('/').pop()).join(',').length+':'+c.slice(0,3).map(x=>(x.getAttribute('href')||'').split('/').pop()).join(','),areas:[...document.querySelectorAll('.nwl-ach')].slice(0,8).map(x=>x.textContent.trim()).join('|'),count:(document.querySelector('.nwl-count')||{}).textContent,pins:document.querySelectorAll('.nwl-map .leaflet-marker-icon,.nwl-map path').length,note:((document.querySelector('.nwl-note:not([hidden])')||{}).textContent||'').slice(0,60),noph:document.querySelectorAll('.nwl-noph').length,crumbs:document.querySelectorAll('.nwbc').length,over:document.documentElement.scrollWidth-innerWidth}});
  console.log('RES',mode,net,w,u,'old',old<0?0:(L[old+1]||[99999])[0]-L[old][0],'new at',nw&&nw[0],JSON.stringify(st),errs.join('|'));
  await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
