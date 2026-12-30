// Yılbaşı Aura'sı: 11 Ocak 2027 00:00'a (TR) kadar /s.js sonuna küçük bir yükleyici ekler, /aura/ dosyalarını depodan verir.
// Bir şey ters giderse site eski hâliyle çalışır.
const SON=1799614800000;
const KOK='https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan/436cf432301d4887a8d5e4ca538e3d3c8fac4928/sunucu/site/aura/';
const DOSYA={'gala.js':'text/javascript; charset=utf-8','gala-yuz.webp':'image/webp','gala-dar.webp':'image/webp','gala-genis.webp':'image/webp','gala-durus.webp':'image/webp'};
const EK=`\n;(()=>{if(Date.now()<${SON}&&!window.__ay){window.__ay=1;const s=document.createElement('script');s.src='/aura/gala.js?v=1';s.async=true;document.head.append(s)}})();`;
export async function yilbasi(r,env,ctx,simdi=Date.now()){
const u=new URL(r.url);if(r.method!=='GET'&&r.method!=='HEAD')return null;
if(u.pathname==='/s.js'){if(simdi>=SON)return null;
try{const a=await env.ASSETS.fetch(new Request(u.origin+'/s.js'));if(a.status!==200)return null;
const et='"'+(a.headers.get('etag')||'').replace(/W\/|"/g,'')+'-y1"',h=new Headers(a.headers);h.set('etag',et);h.set('content-type','text/javascript; charset=utf-8');h.delete('content-length');
if((r.headers.get('if-none-match')||'').replace(/W\//g,'').includes(et))return new Response(null,{status:304,headers:h});
return new Response(r.method==='HEAD'?null:await a.text()+EK,{headers:h})}catch{return null}}
if(!u.pathname.startsWith('/aura/'))return null;
const ad=u.pathname.slice(6),tur=Object.hasOwn(DOSYA,ad)?DOSYA[ad]:null;if(!tur||simdi>=SON)return new Response('',{status:404,headers:{'cache-control':'no-store'}});
const an=new Request(u.origin+'/aura/'+ad+'?k='+KOK.split('/')[5].slice(0,9)),depo=globalThis.caches?.default;
try{const v=await depo?.match(an);if(v)return r.method==='HEAD'?new Response(null,v):v;
const y=await fetch(KOK+ad);if(!y.ok)throw 0;const b=await y.arrayBuffer();if(!b.byteLength)throw 0;
const c=new Response(b,{headers:{'content-type':tur,'cache-control':'public, max-age=1209600','x-content-type-options':'nosniff'}});
if(depo)ctx.waitUntil(depo.put(an,c.clone()));return r.method==='HEAD'?new Response(null,c):c}catch{return new Response('',{status:502,headers:{'cache-control':'no-store'}})}}
