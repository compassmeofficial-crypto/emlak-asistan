// Yilbasi Aura'si: ana sayfaya yuruyerek gelir, selam verir, sol alttaki yuvarlaga girer. 10 Ocak 2027 gecesi kendiliginden kalkar.
// Ziyaretci basina bir kez. Hareketi azalt, veri tasarrufu ya da yavas baglantida yalnizca yuvarlagin resmi degisir. (Gama, 30.12.2026)
(()=>{
const SON=1799614800000;if(Date.now()>SON)return;
const T={tr:['Mutlu yıllar, ben Aura!','Compass Pro’yu birlikte gezelim mi?','Gezelim','Şimdi değil'],
en:['Happy New Year, I’m Aura!','Shall we take a look around Compass Pro together?','Let’s go','Not now'],
de:['Frohes neues Jahr, ich bin Aura!','Wollen wir uns Compass Pro gemeinsam ansehen?','Los geht’s','Jetzt nicht'],
fr:['Bonne année, je suis Aura !','On découvre Compass Pro ensemble ?','C’est parti','Pas maintenant'],
es:['¡Feliz año nuevo, soy Aura!','¿Recorremos juntos Compass Pro?','Vamos','Ahora no'],
it:['Buon anno, sono Aura!','Scopriamo insieme Compass Pro?','Andiamo','Non ora'],
pt:['Feliz ano novo, sou a Aura!','Vamos conhecer o Compass Pro juntos?','Vamos','Agora não'],
ru:['С Новым годом, я Aura!','Посмотрим Compass Pro вместе?','Посмотрим','Не сейчас'],
uk:['З Новим роком, я Aura!','Оглянемо Compass Pro разом?','Оглянемо','Не зараз'],
pl:['Szczęśliwego Nowego Roku, jestem Aura!','Obejrzymy razem Compass Pro?','Chodźmy','Nie teraz'],
nl:['Gelukkig nieuwjaar, ik ben Aura!','Zullen we samen Compass Pro bekijken?','Kom mee','Nu niet'],
el:['Καλή χρονιά, είμαι η Aura!','Να δούμε μαζί το Compass Pro;','Πάμε','Όχι τώρα'],
az:['Yeni iliniz mübarək, mən Aura!','Compass Pro ilə birlikdə tanış olaq?','Gedək','İndi yox'],
ar:['سنة سعيدة، أنا Aura!','هل نتجوّل معًا في Compass Pro؟','هيا بنا','ليس الآن'],
fa:['سال نو میلادی مبارک، من Aura هستم!','با هم نگاهی به Compass Pro بیندازیم؟','برویم','الان نه'],
zh:['新年快乐，我是 Aura！','一起看看 Compass Pro 吧？','走吧','暂时不用'],
ja:['新年おめでとうございます、Aura です！','Compass Pro を一緒に見てみませんか？','見てみる','今はしない'],
ko:['새해 복 많이 받으세요, 저는 Aura예요!','Compass Pro를 함께 둘러볼까요?','둘러보기','나중에'],
hi:['नया साल मुबारक, मैं Aura हूँ!','क्या हम साथ में Compass Pro देखें?','चलिए','अभी नहीं'],
id:['Selamat tahun baru, saya Aura!','Mau berkeliling Compass Pro bersama?','Ayo','Nanti saja']};
const K='/aura/',V='?v=1',d=document,az=matchMedia('(prefers-reduced-motion:reduce)').matches;
const yuz=()=>d.querySelectorAll('.asd,.asp header').forEach(e=>{e.querySelectorAll('source').forEach(s=>s.remove());const i=e.querySelector('img');if(i)i.src=K+'gala-yuz.webp'+V});
const bekle=(f,o,n=200)=>{const g=()=>{if(f())o();else if(n-->0)setTimeout(g,250)};g()};
bekle(()=>d.querySelector('.asd img'),()=>{yuz();
const y=/^\/(?:([a-z]{2})\/)?$/.exec(location.pathname);if(!y)return;const dil=y[1]||'tr',t=T[dil];if(!t)return;
const c=navigator.connection||{};if(az||c.saveData||/2g|3g/.test(c.effectiveType||'')||innerHeight<560)return;
try{if(localStorage.auraYil)return}catch(e){return}
const sag=()=>{let a=0,b=innerWidth;const h=d.querySelector('main section');if(!h||innerWidth<1100)return 0;const m=d.querySelector('main h1')?.getBoundingClientRect();if(!m)return 0;
 h.querySelectorAll('h1,p,a').forEach(e=>{const r=d.createRange();r.selectNodeContents(e);const q=r.getBoundingClientRect();if(q.width&&Math.abs((q.left+q.right)/2-(m.left+m.right)/2)<m.width*.8)a=Math.max(a,q.right)});return a>200&&a<innerWidth*.62?a:0};
let bos=0;const kap=()=>{bos=uygun()?bos+1:0;return bos>9},uygun=()=>!d.querySelector('.acl,.kur,.ymsj,.kzk')&&!/bekle|kilit/.test(d.documentElement.className)&&!d.hidden&&d.querySelector('.asp')?.hidden!==false&&scrollY<innerHeight*.5;
const genis=sag()>0,al=n=>fetch(K+n+'.webp'+V).then(r=>{if(!r.ok)throw 0;return r.blob()}).then(b=>URL.createObjectURL(b));
Promise.all([al(genis?'gala-genis':'gala-dar'),al('gala-durus')]).then(([a,b])=>bekle(kap,()=>oyna(a,b),240)).catch(()=>{});
function oyna(gel,dur){
try{localStorage.auraYil=1;sessionStorage.asisg=1}catch(e){}
const W=innerWidth,H=innerHeight,cem=d.querySelector('.asd'),rtl=d.documentElement.dir==='rtl'||/^(ar|fa)$/.test(dil);
const boy=genis?Math.min(350,H*.46):Math.min(W>700?300:238,H*.285),S=boy/545,hed=genis?Math.min(Math.max(sag()+44,W*.4),W-430):Math.max(182*S,W>700?150:0);
const VL=hed-182*S,ust=H-(genis?10:7)-608*S,bs=genis?6.4:4.2,top=genis?9.63:7.4;
const st=d.createElement('style');st.textContent=`
.ay,.ay img{position:fixed;left:0;top:0;pointer-events:none}.ay{z-index:46;inset:0;filter:drop-shadow(0 10px 14px #0008);transform-origin:${hed}px ${ust+150*S}px}
.ab{position:fixed;z-index:48;box-sizing:border-box;background:linear-gradient(160deg,#fffdf6,#fbf1dc);color:#0b2348;border:1.5px solid #e7b955;border-radius:20px;padding:12px 13px;box-shadow:0 16px 44px #000b,0 0 0 4px #e7b95526;transform-origin:0 40%;opacity:0;scale:.88;transition:opacity .35s,scale .35s cubic-bezier(.2,1.3,.4,1);visibility:hidden}
.ab.ac{opacity:1;scale:1;visibility:visible}.ab b{display:block;font-size:16.5px;line-height:1.25;color:#8c1220;margin-bottom:5px}.ab p{margin:0 0 10px;font-size:15px;line-height:1.35}
.ab div{display:flex;flex-wrap:wrap;gap:2px}.ab a,.ab button{font:inherit;font-weight:800;font-size:14px;line-height:1.3;border-radius:12px;padding:10px 12px;border:0;cursor:pointer;text-decoration:none;background:none;color:#41557a}
.ab a{background:linear-gradient(#f9d57a,#e9a92f);color:#0b2348}.ab a:focus-visible,.ab button:focus-visible{outline:3px solid #2f7bff;outline-offset:2px}
.ab i{position:absolute;width:15px;height:15px;background:#fefaf0;border:solid #e7b955;border-width:0 0 1.5px 1.5px;rotate:45deg;left:-9px;top:30px}
.ag .ab{padding:17px 20px}.ag .ab b{font-size:22px}.ag .ab p{font-size:17px;margin-bottom:13px}.ag .ab a,.ag .ab button{font-size:16px;padding:10px 15px}.ag .ab i{top:42px}
.apr{position:fixed;inset:0;z-index:47;pointer-events:none}
html.ayv .asd{opacity:0!important;scale:.6;pointer-events:none}.asd{transition:opacity .3s,scale .45s cubic-bezier(.2,1.6,.4,1)}html.ayv .kip,.asv{visibility:hidden!important}`;d.head.append(st);
const kok=d.createElement('div');if(genis)kok.className='ag';
const sah=d.createElement('div');sah.className='ay';sah.setAttribute('aria-hidden','true');
const res=(w,sol)=>{const i=new Image();i.alt='';i.style.cssText=`width:${w/.9*S}px;height:${640*S}px;left:${VL+sol*S}px;top:${ust}px`;return i};
const i1=genis?res(703,-421.6):res(324,0),i2=res(324,0);
const bal=d.createElement('div');bal.className='ab';bal.setAttribute('role','dialog');bal.setAttribute('aria-label',t[0]);if(rtl)bal.dir='rtl';
const el=(n,x)=>{const e=d.createElement(n);if(x)e.textContent=x;return e},dg=el('div'),git=el('a',t[2]),yok=el('button',t[3]);git.href=dil==='tr'?'/gez/':'/'+dil+'/try/';yok.type='button';dg.append(git,yok);bal.append(el('i'),el('b',t[0]),el('p',t[1]),dg);
const bx=genis?hed+92*boy/350:hed+Math.max(52,58*boy/238);bal.style.left=bx+'px';bal.style.width=Math.min(genis?330:300,W-bx-12)+'px';bal.style.bottom=(genis?boy*.63:102)+'px';
const cv=d.createElement('canvas');cv.className='apr';const O=Math.min(2,devicePixelRatio||1);cv.width=W*O;cv.height=H*O;cv.style.cssText=`width:${W}px;height:${H}px`;const x=cv.getContext('2d');
kok.append(sah,cv,bal);const R=Math.random;let P=[],bitti=0,cik=0,cikAn=0,once=0,bas=0,sy=scrollY;
const at=(n,px,py,sx,sy,v)=>{for(;n>0;n--)P.push({x:px+(R()-.5)*sx,y:py+(R()-.5)*sy,u:(R()-.5)*v,w:-R()*v*.6-4,o:0,m:.7+R()*1.1,s:genis?2+R()*4:1.5+R()*3,z:R()<.45,f:R()*6})};
const ciz=dt=>{x.setTransform(O,0,0,O,0,0);x.clearRect(0,0,W,H);x.globalCompositeOperation='lighter';P=P.filter(p=>(p.o+=dt)<p.m);for(const p of P){p.x+=p.u*dt;p.y+=p.w*dt;p.w+=26*dt;const a=Math.max(0,Math.sin(Math.PI*p.o/p.m)*(.65+.35*Math.sin(p.o*14+p.f))),s=p.s*(.6+.4*a);
 x.fillStyle=`rgba(255,205,105,${.16*a})`;x.beginPath();x.arc(p.x,p.y,s*2.2,0,7);x.arc(p.x,p.y,s*1.3,0,7);x.fill();x.fillStyle=`rgba(255,246,214,${a})`;x.beginPath();if(p.z)for(let i=0;i<8;i++){const w=i*Math.PI/4,z=i%2?s*.28:s*1.5;x.lineTo(p.x+Math.cos(w)*z,p.y+Math.sin(w)*z)}else x.arc(p.x,p.y,s*.45,0,7);x.fill()}};
let bir=0;const kare=z=>{if(bitti&&!P.length){cv.remove();return}const dt=Math.min(.05,(z-once)/1000||0);once=z;const u=(z-bas)/1000;bir+=dt*60;
 if(!d.hidden)for(;bir>=1;bir--){const e=u;if(cik){const q=(z-cikAn)/1000,m=Math.min(1,q/.75),n=m*m*(3-2*m),r=cem.getBoundingClientRect(),cx=r.left+r.width/2,cy=r.top+r.height/2;if(q<.65&&R()<.5)at(1,hed+(cx-hed)*n,ust+150*S+(cy-ust-150*S)*n,40,60,40)}
  else{const yol=genis?VL+(152-421.6*Math.max(0,1-e/4.17))*S:Math.min(hed,e*76*S/.437-6);if(genis&&e<.75)at(3,yol,ust+300*S,90,300,60);else if(e<(genis?5.6:2.5)&&R()<.3)at(1,yol-12,ust+(80+R()*490)*S,60,40,25);if(R()<.09)at(1,hed,ust+330*S,250*S,520*S,14)}}
 ciz(dt);requestAnimationFrame(kare)};
const zam=[];const son=(hizli)=>{if(cik)return;cik=1;cikAn=performance.now();zam.forEach(clearTimeout);bal.classList.remove('ac');removeEventListener('scroll',kay);removeEventListener('keydown',tus);removeEventListener('resize',boyut);
 const r=cem.getBoundingClientRect(),cx=r.left+r.width/2,cy=r.top+r.height/2;sah.style.transition='transform .75s cubic-bezier(.45,0,.4,1),opacity .28s .44s';sah.style.transform=`translate(${cx-hed}px,${cy-ust-150*S}px) scale(.2)`;sah.style.opacity=0;
 setTimeout(()=>{d.documentElement.classList.remove('ayv');at(24,cx,cy,70,70,120)},470);setTimeout(()=>{sah.remove();bal.remove();bitti=1;[gel,dur].forEach(u=>URL.revokeObjectURL(u))},900)};
const kay=()=>{if(Math.abs(scrollY-sy)>innerHeight*.35)son()},tus=e=>{if(e.key==='Escape')son()},boyut=()=>{if(Math.abs(innerWidth-W)>40)son()};
yok.onclick=()=>son();i1.src=gel;i2.style.visibility='hidden';
i1.decode().then(()=>{d.body.append(kok);d.documentElement.classList.add('ayv');if(genis){sah.style.opacity=0;sah.getBoundingClientRect();sah.style.transition='opacity .9s';sah.style.opacity=1}
 sah.append(i1);bas=once=performance.now();requestAnimationFrame(kare);
 zam.push(setTimeout(()=>{bal.classList.add('ac')},bs*1000),setTimeout(()=>{i2.src=dur;sah.append(i2);i2.decode().catch(()=>{}).then(()=>requestAnimationFrame(()=>requestAnimationFrame(()=>{i2.style.visibility='';i1.style.visibility='hidden'})))},top*1000),setTimeout(()=>son(),(bs+12)*1000));
 addEventListener('scroll',kay,{passive:true});addEventListener('keydown',tus);addEventListener('resize',boyut)}).catch(()=>{});
}});
})();
