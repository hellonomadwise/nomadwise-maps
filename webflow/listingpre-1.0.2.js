(function(){try{
if(!/^\/coworking\/[a-z0-9-]+\/?$/i.test(location.pathname)||window.top!==window.self||localStorage.getItem('nw_preview')==='0')return;
var d=document.documentElement,h=document.head;
d.classList.add('nwv2-pre','nwv2-w','nwv2-pic');
var p='html.nwv2-pre.nwv2-pic ',b='body:not(.nwv2-hasph) .image-div-mobile ';
var s=document.createElement('style');
s.textContent='html.nwv2-pre .card_template_padding{opacity:0}'+
'@media (max-width:767px){'+
p+'.card_template_padding{opacity:1}'+
p+'.card_template_padding>:not(.image-div-mobile){opacity:0;transition:none}'+
p+'body:not(.nwv2-hasph) .image-div-mobile{height:auto!important;min-height:0!important;aspect-ratio:auto!important}'+
p+b+'.div-block-209{height:112px!important;margin:8px 12px 0!important;padding:0!important;width:auto!important;border-radius:8px;overflow:hidden}'+
p+b+'.w-slider{height:112px!important;width:100%!important;background:none}'+
p+b+'.w-slider-mask{display:flex!important;gap:4px;height:112px!important;width:100%!important;border-radius:0}'+
p+b+'.w-slide{flex:1 1 0!important;min-width:0;width:auto!important;height:112px!important;margin:0!important;transform:none!important;visibility:visible!important;background:#E9ECEF}'+
p+b+'.w-slide:nth-child(n+4),'+p+b+'.w-slide.w-condition-invisible,'+p+b+'.w-slide:has(img.w-dyn-bind-empty),'+p+b+'.w-slider-arrow-left,'+p+b+'.w-slider-arrow-right,'+p+b+'.w-slider-nav{display:none!important}'+
p+b+'.w-slide img{display:block;width:100%!important;height:112px!important;aspect-ratio:auto!important;object-fit:cover!important;border-radius:0!important}'+
'}'+
'@media (min-width:1200px) and (max-width:1919px){html.nwv2-w .navbar-2 .container-10{max-width:min(1320px,calc(100vw - 96px))!important;width:100%}}';
h.appendChild(s);
var show=function(){d.classList.remove('nwv2-pre')};
setTimeout(show,window.innerWidth<768?6500:2500);
var j=document.createElement('script');j.src='https://nomadmaps.io/prices.js';j.async=true;j.onerror=show;h.appendChild(j);
var c=document.createElement('link');c.rel='preconnect';c.href='https://xclqfbuwrijpwtgbvrim.supabase.co';c.crossOrigin='';h.appendChild(c);
}catch(e){}})();
