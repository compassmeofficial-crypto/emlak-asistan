# her asil dosya paketten birebir cikiyor mu
import subprocess,struct,hashlib,os
from paketle import gr,D,C
l=[x.split('\t') for x in subprocess.run(['git','-C',D,'ls-tree','-r','HEAD','tr'],capture_output=True,text=True).stdout.strip().split('\n')]
on={};n=h=0
def ac(y):
    b=open(f'{C}/{y}','rb').read();assert b[:3]==b'CP1';a=struct.unpack('<H',b[3:5])[0];i=5;t=[]
    for _ in range(a):
        u=b[i];ad=b[i+1:i+1+u].decode();s=struct.unpack('<I',b[i+1+u:i+5+u])[0];i+=5+u;t.append((ad,s))
    o={}
    for ad,s in t:o[ad]=b[i:i+s];i+=s
    assert i==len(b);return o
for m,y in l:
    g=gr(y)
    if g is None: continue
    if g[1] is None: v=open(f'{C}/{g[0]}','rb').read()
    else:
        if g[0] not in on:
            if len(on)>3000: on.clear()
            on[g[0]]=ac(g[0])
        v=on[g[0]][g[1]]
    n+=1; h+=hashlib.sha1(b'blob %d\0'%len(v)+v).hexdigest()!=m.split()[2]
print('kontrol',n,'farkli',h)
