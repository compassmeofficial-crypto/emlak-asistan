"""Aura'nın programdaki hareket kütüphanesi. Her klip aynı duruşta (eli belinde) başlar ve biter; 60 kare/sn."""
import sys,os,hashlib,bisect,subprocess,json
sys.path.insert(0,'/home/claude/tools')
import numpy as np
from PIL import Image
from duzgun import kare,ayna,ara
ON='/home/claude/tasarim/onbellek2'; CIK='/home/claude/tasarim/klip'; os.makedirs(ON,exist_ok=True); os.makedirs(CIK,exist_ok=True)
G=1/24; R=('tf',160,0,0); r=lambda a,b: list(range(a,b+(1 if b>a else -1),1 if b>a else -1))
def kur(*par):
    Z=[(0,R if par[0]!='yok' else None)]; Z=[] if par[0]=='yok' else Z; t=0
    for p in par:
        if p=='yok': continue
        if p=='R': t+=.22; Z.append((t,R)); continue
        kl,ns,hiz,bag=p[:4]; dx=p[4] if len(p)>4 else 0
        for i,n in enumerate(ns):
            d=bag if i==0 else abs(n-ns[i-1])*G/hiz
            if Z: t+=d
            Z.append((t,(kl,n,dx(n) if callable(dx) else dx,0)))
    return Z
BAS={n:0 for n in range(50,90)}
def basx(n):   # af karelerinde başın yeri 240'ta kalsın
    k=np.asarray(kare('af',n)).astype(int); m=(k[...,1]-np.maximum(k[...,0],k[...,2]))<100; return 240-round(np.nonzero(m[70:140])[1].mean())
def yumusak(a,b):  # uçlarda yavaşlayan
    return [('tf',[n],1,G*(1+1.4*(1-min(1,min(abs(n-a),abs(n-b))/5)))) for n in r(a,b)]
KL={
 'dinlen': lambda: kur(*yumusak(160,186),*yumusak(185,161),('tf',[160],1,G*2)),
 'goster': lambda: kur(('tf',r(156,120),1.25,.16)),
 'tut':    lambda: kur('yok',('tf',r(120,127),.5,0),('tf',r(126,120),.5,G*2)),
 'indir':  lambda: kur('yok',('tf',r(120,156),1.05,0),'R'),
 'selam':  lambda: kur(('tf',r(191,219),1.05,.16),('tf',r(218,192),1.15,G*1.5),'R'),
 'cevir':  lambda: [(0,R),(.42,('tf',160,0,1))],
 'yuru':   lambda: kur('yok',('wf',r(56,61),1.3,0),('wf',r(17,56),1.3,G/1.3)),
 'dur':    lambda: kur('yok',('wf',[56],1,0,-44),('af',r(56,76),1.05,.12),('tf',r(143,156),1.0,.36),'R'),
 'durgoster': lambda: kur('yok',('wf',[56],1,0,-44),('af',r(56,76),1.05,.12),('tf',r(141,120),1.05,.42)),
 'kalk':   lambda: kur(('tf',r(154,145),1.5,.1),('af',r(76,57),1.6,.26,basx),('wf',[56],1,.1)),
 'sinek1': lambda: kur(('uf',r(9,52),1.05,.22),('uf',r(59,82),1.0,G*1.5),('uf',r(85,200),1.12,G*2),'R'),
 'sinek2': lambda: kur(('sf',r(17,170),1.08,.22),'R'),
 'sinek3': lambda: kur(('bf',r(20,152),1.08,.22),'R'),
 'dus':    lambda: kur(('df',r(27,70),1.0,.18),('df',r(76,160),1.1,G*2),'R'),
 'parmak': lambda: kur(('df',r(160,226),1.05,.2),'R'),
}
def anahtar(x,y,k): return ON+'/'+hashlib.md5(repr((x,y,k,3)).encode()).hexdigest()[:16]
def al(k): im=kare(*k[:3]); return ayna(im) if k[3] else im
def uret(ad,FPS=60):
    Z=KL[ad](); C=[max(1,round((Z[i+1][0]-Z[i][0])*120)) for i in range(len(Z)-1)]; i=0
    while i<len(C):
        j=i
        while j<len(C) and C[j]==C[i] and j-i<30: j+=1
        e=[q for q in range(i,j) if not os.path.exists(anahtar(Z[q][1],Z[q+1][1],C[q])+f'_{C[q]-1}.png')]
        if e:
            s,b=e[0],e[-1]+1; K=[al(Z[q][1]) for q in range(s,b+1)]; k=C[i]; L=ara(K,k) if k>1 else K
            for q in range(s,b):
                for m in range(k): L[(q-s)*k+m].save(anahtar(Z[q][1],Z[q+1][1],k)+f'_{m}.png',compress_level=1)
        i=j
    T=[z[0] for z in Z]; N=round(T[-1]*FPS); P=[]
    for n in range(N):
        t=n/FPS; q=min(len(C)-1,bisect.bisect_right(T,t+1e-9)-1); f=(t-T[q])/(T[q+1]-T[q]); P.append(anahtar(Z[q][1],Z[q+1][1],C[q])+f'_{min(C[q]-1,int(f*C[q]+1e-6))}.png')
    json.dump(P,open(f'{CIK}/{ad}.json','w')); print(ad,N,'kare',round(T[-1],2),'sn',flush=True)
if __name__=='__main__':
    for a in (sys.argv[1:] or KL): uret(a)
