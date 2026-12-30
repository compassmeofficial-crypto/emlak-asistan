"""Bütün Aura kliplerini aynı boya, aynı ayak ve baş hizasına getirir."""
import sys; sys.path.insert(0,'/home/claude/tools')
from PIL import Image
import numpy as np, functools
from ara import ara
T='/home/claude/tasarim/'
# klip: (tepe, taban, başın x'i) dinlenme karesinden
OLCU={'tf':(64,605,188),'af':(63,605,None),'wf':(51,606,172),'sf':(39,611,175),'uf':(47,611,172),'bf':(40,610,174),'df':(54,605,180)}
@functools.lru_cache(30)
def kare(kl,n,dx=0):
    im=Image.open(f'{T}{kl}/{n:03d}.png').convert('RGB'); a=np.asarray(im); bg=tuple(int(v) for v in np.median(a[2:30,2:20].reshape(-1,3),0))
    t,b,x=OLCU[kl]; s=541/(b-t); hx=(x if x else 120); 
    im2=im.resize((round(360*s),round(640*s)),Image.LANCZOS); o=Image.new('RGB',(480,640),(28,220,44)); 
    # zemini tek yeşile çek
    f=np.asarray(im2).astype(np.float32); B=np.array(bg,np.float32); g,m=f[...,1],np.maximum(f[...,0],f[...,2]); K=B[1]-max(B[0],B[2]); al=1-np.clip((g-m-.10*K)/(.66*K),0,1); al=np.clip((al-.06)/.9,0,1)[...,None]
    c=np.clip((f-(1-al)*B)/np.maximum(al,.06),0,255); c[...,1]=np.minimum(c[...,1],np.maximum(c[...,0],c[...,2])); H=np.array((28,220,44),np.float32); f=(c*al+H*(1-al)).clip(0,255).astype(np.uint8)
    o.paste(Image.fromarray(f),(round(240-hx*s+dx),round(605-b*s))); return o
def ayna(k): return k.transpose(Image.FLIP_LEFT_RIGHT)
