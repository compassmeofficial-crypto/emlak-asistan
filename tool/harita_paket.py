# Harita dosyaları -> Cloudflare paketleri: HARITA=arazi PAKET=paket python3 tool/harita_paket.py   (lib/harita_onbellek.dart okur)
# arazi-veri -> paketler. Paket: b'CP1' + u16 adet + adet x (u8 ad boyu, ad, u32 boy) + icerikler (gz halleri aynen)
import subprocess,struct,os,collections,shutil,sys,re
D=os.environ.get('HARITA','arazi'); C=os.environ.get('PAKET','paket')  # arazi-veri dalının kopyası ve çıktı
def gr(y):
    p=y.split('/')            # tr/...
    if p[1]=='k': r=int(p[2]);x=int(p[3].split('.')[0]); return f'k/{r//4}/{x//4}.p', f'{r}/{x}'
    if p[1]!='p': return None
    a=p[2]
    if a=='s': return None
    if a in('b','t','n') and len(p)==5:
        n={'b':2,'t':4,'n':8}[a]; r=int(p[3]);x=int(p[4].split('.')[0]); return f'{a}/{r//n}/{x//n}.p', f'{r}/{x}'
    if a=='c': r=int(p[4]);x=int(p[5].split('.')[0]); return f'c/{p[3]}/{r//2}/{x//2}.p', f'{r}/{x}'
    if a in('0','1','2'): r=int(p[3]);x=int(p[4].split('.')[0]); return f'{a}/{r//2}/{x//2}.p', f'{r}/{x}'
    return '/'.join(p[2:]),None
if __name__=='__main__':
    l=[x.split('\t') for x in subprocess.run(['git','-C',D,'ls-tree','-r','HEAD','tr'],capture_output=True,text=True).stdout.strip().split('\n')]
    pk=collections.defaultdict(list); tek={}; atla=0
    for m,y in l:
        g=gr(y); sha=m.split()[2]
        if g is None: atla+=1; continue
        if g[1] is None: tek[g[0]]=sha
        else: pk[g[0]].append((g[1],sha))
    shutil.rmtree(C,ignore_errors=True)
    c=subprocess.Popen(['git','-C',D,'cat-file','--batch'],stdin=subprocess.PIPE,stdout=subprocess.PIPE)
    def al(s):
        c.stdin.write((s+'\n').encode());c.stdin.flush();n=int(c.stdout.readline().split()[2]);b=c.stdout.read(n);c.stdout.read(1);return b
    def yaz(y,b):
        f=f'{C}/{y}';os.makedirs(os.path.dirname(f),exist_ok=True);open(f,'wb').write(b);return len(b)
    B=[];
    for y,s in tek.items(): B.append((yaz(y,al(s)),y))
    for y,v in pk.items():
        v.sort();ic=[al(s) for _,s in v];h=b'CP1'+struct.pack('<H',len(v))
        for (a,_),i in zip(v,ic): h+=struct.pack('B',len(a))+a.encode()+struct.pack('<I',len(i))
        B.append((yaz(y,h+b''.join(ic)),y))
    n=collections.Counter(y.split('/')[0] for _,y in B)
    print('dosya',len(B),'MB',sum(b for b,_ in B)//10**6,'atlanan',atla,'girdi',len(l)); print(dict(n)); print('en buyuk',sorted(B)[-4:])
