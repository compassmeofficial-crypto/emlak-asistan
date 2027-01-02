# imza.webp'nin kesilen sonunu ekler: pırıltılar dökülüp söner, R'nin parıltısı altına döner. Var olan kareler yeniden sıkıştırılmaz.
import io,struct,sys,subprocess
import numpy as np
from PIL import Image
from scipy import ndimage as nd
yol=sys.argv[1]; cikis=sys.argv[2]; N=32
ham=subprocess.run(['git','show','eb48a4da7:assets/kurulum/imza.webp'],capture_output=True,check=True,cwd=yol).stdout
im=Image.open(io.BytesIO(ham)); n=im.n_frames; F=[]
for i in range(n):
    im.seek(i)
    if i==40: plaka=np.asarray(im.convert('RGB'),np.float32)
    if i>=100: F.append(im.convert('RGB').copy())
F=np.stack([np.asarray(f,np.float32) for f in F]); son=F[-1]; L=F.mean(3)
W=son.shape[1];H=son.shape[0]; xx=np.arange(W)[None,:]; yy=np.arange(H)[:,None]
# harfler: son karelerde her noktanın en karanlık hali (pırıltılar ışık ekler); harf dışı: imza başlamadan önceki kare
k=L[-11:]; sr=np.argsort(k,0)[1]; kar=np.take_along_axis(F[-11:],sr[None,...,None],0)[0]
yazi=(yy>H*.46)&(yy<H*.64)&(xx>W*.33)&(xx<W*.668)
harf=yazi&(kar[...,0]-kar[...,2]>25)&(kar[...,0]>120)
# harflerin yeri: aynı yazı tipi (Great Vibes) altın bölgeye oturtulur
from PIL import ImageFont,ImageDraw
ham_h=harf.astype(np.float32); en=(-1,)
def ciz(b):
    f=ImageFont.truetype(yol+'/assets/fonts/GreatVibes-Regular.ttf',b); x0,y0,x1,y1=f.getbbox('by Raina Kara'); g=Image.new('L',(x1-x0,y1-y0)); ImageDraw.Draw(g).text((-x0,-y0),'by Raina Kara',font=f,fill=255); return np.asarray(g,np.float32)/255
from scipy.signal import fftconvolve
for b in np.arange(50,90,.5):
    g=ciz(float(b)); c=fftconvolve(ham_h-.35,g[::-1,::-1],mode='valid')
    if c.size==0: continue
    j=np.unravel_index(c.argmax(),c.shape); v=c[j]
    if v>en[0]: en=(v,b,j)
print('yazi boyu',en, 'ortusme',en[0])
g=ciz(float(en[1])); y0,x0=en[2]; M=np.zeros((H,W),np.float32); M[y0:y0+g.shape[0],x0:x0+g.shape[1]]=g; harf=M>.4
print('iou',(harf&(ham_h>0)).sum()/(harf|(ham_h>0)).sum(), 'harfin altinla kapli orani',(ham_h[harf]>0).mean())
genis=nd.gaussian_filter(nd.binary_dilation(harf,iterations=3).astype(np.float32),1.0)[...,None]
# gök iki kare arasında hafif değişir: yavaş değişen fark plakaya eklenir
fd=son-plaka; ag=((np.abs(fd).max(2)<14)&(genis[...,0]<.02)).astype(np.float32); pay=nd.gaussian_filter(ag,14)+1e-3
plaka=plaka+np.stack([nd.gaussian_filter(fd[...,c]*ag,14)/pay for c in range(3)],2)
temiz=plaka*(1-genis)+kar*genis
fark=np.abs(son-temiz).max(2); bolge=(yy>H*.44)&(yy<H*.80)&(xx>W*.44)&(xx<W*.72)
isik=np.clip((son-temiz).max(2),0,None)
kor=bolge&(isik>9); kor=nd.binary_dilation(nd.binary_opening(kor,iterations=1)|(bolge&(isik>24)),iterations=4); yum=nd.gaussian_filter(kor.astype(np.float32),2)[...,None]
Rb=(xx<W*.505)
# R'nin parlak hali: 150. kareden altın R
taban=son*(1-yum)+temiz*yum
rm=nd.gaussian_filter((nd.binary_dilation(harf,iterations=3)&(xx<W*.52)).astype(np.float32),1.2)[...,None]
taban=taban*(1-rm)+F[-11]*rm
S=np.clip(son-taban,0,None); P=S*(~Rb)[...,None]*yum
parla=nd.gaussian_filter(harf.astype(np.float32),.6)
p=P.max(2); tepe=(nd.maximum_filter(p,9)==p)&(p>40); et,ad=nd.label(tepe)
uz,ix=nd.distance_transform_edt(et==0,return_indices=True); sahip=et[ix[0],ix[1]]*(p>6)
rng=np.random.default_rng(7); kut=nd.find_objects(sahip)
T=[(i+1,b,rng.uniform(-14,22),rng.uniform(18,60),rng.uniform(.45,1.15),rng.uniform(0,6.28)) for i,b in enumerate(kut) if b]
print('tane',len(T)); cik=[]
for f in range(1,N+1):
    t=f/25; x0=W*.425+15*f; w=(np.exp(-((xx-x0)/26.)**2)*parla*.85)[...,None]; o=taban*(1-w)+np.array([255,252,244],np.float32)*w
    for no,b,vx,vy,om,fa in T:
        a=max(0,1-t/om)
        if a<=0: continue
        a=a**.8*(1-.35*min(1,t*6)*(.5+.5*np.sin(fa+t*16)))
        q=P[b]*(sahip[b]==no)[...,None]*a; q=np.pad(q,((1,3),(3,3),(0,0))) ; dx=vx*t; dy=vy*t+55*t*t
        y0=b[0].start-1+int(np.floor(dy)); x0=b[1].start-3+int(np.floor(dx)); fy=dy-np.floor(dy); fx=dx-np.floor(dx)
        q=nd.shift(q,(fy,fx,0),order=1); y1=min(H,y0+q.shape[0]); x1=min(W,x0+q.shape[1])
        if y0<0 or x0<0 or y1<=y0 or x1<=x0: continue
        o[y0:y1,x0:x1]+=q[:y1-y0,:x1-x0]
    cik.append(Image.fromarray(np.clip(o,0,255).astype(np.uint8)))
b=io.BytesIO(); cik[0].save(b,'WEBP',save_all=True,append_images=cik[1:],duration=40,loop=0,quality=90,method=6)
def parca(d):
    i=12
    while i+8<=len(d):
        z=struct.unpack('<I',d[i+4:i+8])[0]; yield d[i:i+4],d[i:i+8+z+(z&1)]; i+=8+z+(z&1)
ek=b''.join(v for t,v in parca(b.getvalue()) if t==b'ANMF')
g=b''.join(v for t,v in parca(ham))+ek
open(cikis,'wb').write(b'RIFF'+struct.pack('<I',len(g)+4)+b'WEBP'+g)
