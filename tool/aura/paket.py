import sys,json,os,subprocess,tempfile
import numpy as np
from PIL import Image
K='/home/claude/tasarim/klip/'; C='/home/claude/emlak-asistan/assets/aura/'; os.makedirs(C,exist_ok=True)
def sac(p):
    a=np.asarray(Image.open(p).convert('RGB'),np.float32); r,g,b=a[...,0],a[...,1],a[...,2]; m=np.maximum(r,b); al=np.clip((1-np.clip((g-m-12)/150,0,1)-.05)/.9,0,1); H=np.array((28,220,44),np.float32)
    c=np.clip((a-(1-al[...,None])*H)/np.maximum(al[...,None],.06),0,255); c[...,1]=np.minimum(c[...,1],np.maximum(c[...,0],c[...,2])); c[al<.01]=0
    return np.dstack([c,al*255]).clip(0,255).astype(np.uint8)
def yap(ad,q=64):
    P=json.load(open(K+ad+'.json')); on={}; k=[480,640,0,0]
    for p in dict.fromkeys(P):
        z=sac(p); on[p]=z; ys,xs=np.nonzero(z[...,3]>6); k=[min(k[0],xs.min()),min(k[1],ys.min()),max(k[2],xs.max()+1),max(k[3],ys.max()+1)]
    x0,y0,x1,y1=[int(v) for v in k]; x1+=(x1-x0)%2; y1=min(640,y1+(y1-y0)%2); x1=min(480,x1)
    W_,H_=round((x1-x0)*.86/2)*2,round((y1-y0)*.86/2)*2
    def ku(z):
        z=np.asarray(Image.fromarray(z[y0:y1,x0:x1],'RGBA').resize((W_,H_),Image.LANCZOS)).copy(); z[z[...,3]<8]=0; return Image.fromarray(z,'RGBA')
    ks={p:ku(z) for p,z in on.items()}
    L=[ks[p] for p in P]; L[0].save(C+ad+'.webp','WEBP',save_all=True,append_images=L[1:],duration=17,loop=0,quality=56,alpha_quality=42,method=4,allow_mixed=True)
    n=getattr(Image.open(C+ad+'.webp'),'n_frames',1); print('kare',n); return [n,x0,y0,x1-x0,y1-y0]
if __name__=='__main__':
    m=json.load(open(C+'klipler.json')) if os.path.exists(C+'klipler.json') else {}
    for ad in sys.argv[1:]:
        m[ad]=yap(ad); im=Image.open(C+ad+'.webp') if False else None; print(ad,m[ad],os.path.getsize(C+ad+'.webp')//1024,'KB',flush=True)
        json.dump(m,open(C+'klipler.json','w'),separators=(',',':'))
