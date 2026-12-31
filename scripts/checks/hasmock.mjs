// Pictures only: two mock-ups of "what this home has and does not have", drawn over the real pages here, never on the site.
import { chromium } from 'playwright'; import fs from 'fs'; fs.mkdirSync('shots',{recursive:true});
const b=await chromium.launch(), IDS=['indonesia-bali-aralea-coliving','indonesia-bali-tanaga-coliving','indonesia-bali-biliq-coliving'];
const css=`.mk{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin:0 0 14px}.mk div{display:flex;align-items:center;gap:10px;min-height:56px;padding:8px 14px;border:1px solid #E3E5E8;border-radius:8px;font:500 14.5px/1.3 Roboto;color:#2C2C2C}.mk svg{width:18px;height:18px;flex:0 0 18px;color:#FF444F}.mk .no{background:#F7F8FA;color:#5B636E}.mk .no svg{color:#8A9099}.mk small{display:block;font:400 12.5px/1.3 Roboto;color:#5B636E}.mkh{margin:4px 0 8px;font:500 14px/1.4 Roboto;color:#5B636E}
.nwc-tags span.mno{background:#F1F2F4;color:#5B636E}.nwc-tags span.mno svg{color:#8A9099}.mkl{display:flex;align-items:center;gap:7px;margin:0 12px 6px;font:400 14px/1.4 Roboto;color:#5B636E}.mkl svg{width:15px;height:15px;flex:0 0 15px;color:#8A9099}
@media(max-width:700px){.mk{grid-template-columns:1fr 1fr}.mk div{padding:8px 10px;gap:8px;font-size:14px}}`;
for (const w of [1300,390]) for (const k of ['A-home','A-side','B-home','B-list']) {
  const c=await b.newContext({viewport:{width:w,height:w<700?844:800},isMobile:w<700,hasTouch:w<700,deviceScaleFactor:1.5}), p=await c.newPage();
  await c.route(/posthog|google-analytics|googletagmanager|page_hit|ahrefs/, r=>r.abort());
  await c.addInitScript(l=>{try{localStorage.setItem('nw_saved_homes',l)}catch(e){}},k==='A-side'?JSON.stringify(IDS):'[]');
  await p.goto('https://www.nomadwise.io/coliving/'+(/home/.test(k)?IDS[0]:'bali'),{waitUntil:'load',timeout:60000}); await p.waitForTimeout(6500);
  if(k==='A-side'){ await p.evaluate(()=>document.querySelector('.nws-open').click()); await p.waitForTimeout(3000); }
  const o=await p.evaluate(({k,css,w})=>{
    const D=document,st=D.createElement('style'); st.textContent=css; D.head.appendChild(st);
    const I=d=>'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'+d+'</svg>', OK=I('<path d="M5 12.5l4.5 4.5L19 7.5"/>'), NO=I('<path d="M6 12h12"/>');
    if(/home/.test(k)){ const t=D.querySelector('.nwc-tags'), s=t.parentNode;
      if(k==='A-home'){ s.querySelector('h2').textContent='What this home has'; const m=D.createElement('div'); m.className='mk'; m.innerHTML=[['Shared kitchen',0],['Coworking space',1],['Private bathroom',1],['Laundry',0],['Cleaning',0],['Outdoor space',1]].map(x=>'<div class="'+(x[1]?'':'no')+'">'+(x[1]?OK:NO)+'<span>'+x[0]+(x[1]?'':'<small>Not mentioned</small>')+'</span></div>').join(''); s.insertBefore(m,t); const h=D.createElement('div'); h.className='mkh'; h.textContent='Also here'; s.insertBefore(h,t); [...t.children].forEach(e=>{if(/coworking|rooftop/i.test(e.textContent))e.remove()}); }
      else { const n=D.createElement('span'); n.className='mno'; n.innerHTML=NO+'No shared kitchen mentioned'; t.appendChild(n); }
      scrollTo(0,s.getBoundingClientRect().top+scrollY-(w<700?420:460)); return s.innerText.replace(/\s+/g,' ').slice(0,200); }
    if(k==='A-side'){ const r=[...D.querySelectorAll('.nws-in tbody tr')], at=r.find(x=>/Google/.test(x.textContent)); [['Shared kitchen',['no','Yes','no']],['Coworking space',['Yes','Yes','Yes']],['Private bathroom',['Yes','Yes','Yes']],['Laundry',['no','no','no']],['Cleaning',['no','Yes','Yes']]].forEach(x=>{const e=D.createElement('tr'); e.innerHTML='<th scope="row">'+x[0]+'</th>'+x[1].map(v=>'<td>'+(v==='Yes'?'<b>Yes</b>':'<i>Not mentioned</i>')+'</td>').join(''); at.parentNode.insertBefore(e,at)}); r.filter(x=>/Bedrooms|Bathrooms/.test(x.firstChild.textContent)).forEach(x=>x.remove()); D.querySelector('.nws-in').scrollTop=w<700?90:0; return D.querySelector('.nws-in').innerText.replace(/\s+/g,' ').slice(0,300); }
    const ch=D.querySelector('#nwcd-chips'), q=D.createElement('button'); q.className='nwl-chip'; q.innerHTML='<svg class="nwl-i" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 3v7a2 2 0 0 0 4 0V3M7 12v9M17 3c-2 1-3 4-3 7h3zM17 10v11"/></svg>Kitchen'; ch.prepend(q);
    const g=D.querySelector('#nwcd-grid'), f=s=>D.querySelector('.nwl-card[data-h="'+s+'"]'), l=['indonesia-bali-aralea-coliving','indonesia-bali-tanaga-coliving'].map(f).filter(Boolean); l.slice().reverse().forEach(e=>g.prepend(e));
    ['indonesia-bali-aralea-coliving','indonesia-bali-biliq-coliving','indonesia-bali-bali-bustle-kuta'].map(f).filter(Boolean).forEach(e=>{const n=D.createElement('div'); n.className='mkl'; n.innerHTML=NO+'No shared kitchen mentioned'; e.insertBefore(n,e.querySelector('.nwl-hp'))});
    scrollTo(0,w<700?330:230); return l.length+'';
  },{k,css,w});
  await p.waitForTimeout(1500); console.log('RES',w,k,o); await p.screenshot({path:`shots/${w}-${k}.jpg`,type:'jpeg',quality:82}); await c.close();
}
for (const x of fs.readdirSync('shots')) { const t=fs.readFileSync('shots/'+x).toString('base64'); for(let i=0;i<t.length;i+=4000) console.log('PIC '+x.replace('.jpg','')+' '+t.slice(i,i+4000)+' '); }
await b.close();
