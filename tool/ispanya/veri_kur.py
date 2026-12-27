import json,glob,re,unicodedata,sys
import pyreadr
K='/home/claude/yedek/dort/assets/data/es/'
import os; os.makedirs(K,exist_ok=True)
CEK='2026-12-28'
def n(s):
    s=unicodedata.normalize('NFKD',s.lower()).encode('ascii','ignore').decode()
    return ' '.join(sorted(re.findall(r'[a-z0-9]+',s)))
IL={'01':'Álava','02':'Albacete','03':'Alicante','04':'Almería','05':'Ávila','06':'Badajoz','07':'Illes Balears','08':'Barcelona','09':'Burgos','10':'Cáceres','11':'Cádiz','12':'Castellón','13':'Ciudad Real','14':'Córdoba','15':'A Coruña','16':'Cuenca','17':'Girona','18':'Granada','19':'Guadalajara','20':'Gipuzkoa','21':'Huelva','22':'Huesca','23':'Jaén','24':'León','25':'Lleida','26':'La Rioja','27':'Lugo','28':'Madrid','29':'Málaga','30':'Murcia','31':'Navarra','32':'Ourense','33':'Asturias','34':'Palencia','35':'Las Palmas','36':'Pontevedra','37':'Salamanca','38':'Santa Cruz de Tenerife','39':'Cantabria','40':'Segovia','41':'Sevilla','42':'Soria','43':'Tarragona','44':'Teruel','45':'Toledo','46':'Valencia','47':'Valladolid','48':'Bizkaia','49':'Zamora','50':'Zaragoza','51':'Ceuta','52':'Melilla'}
# --- fiyat (Ministerio de Vivienda, 2026 Q2)
F={}
for l in open('/home/claude/es/fiyat.txt'):
    p=l.strip().split(';')
    if p[0]=='PROVINCIA': F[p[3]]=float(p[7])
assert len(F)==53,len(F)
C={}
for l in open('/home/claude/es/ccaa.txt'):
    p=l.strip().split(';'); C.setdefault((p[1],p[2]),[]).append((int(p[5]),float(p[7])))
assert len(C)==20 and all(len(v)==6 for v in C.values()),{k:len(v) for k,v in C.items()}
# tek illi bölgeler iki ayrı tablodan aynı çıkmalı
tek={'03':'33','04':'07','06':'39','13':'28','14':'30','15':'31','17':'26','18':'51','19':'52','00':'00'}
for c,p in tek.items():
    a=[v for k,v in C.items() if k[0]==c][0][-1][1]; assert a==F[p],(c,a,F[p])
ser=[{'kod':'VT.00','ad':'España Konut ','veri':[['2026-Q2',F['00']]]}]+[{'kod':'VT.'+k,'ad':IL[k]+' Konut ','veri':[['2026-Q2',F[k]]]} for k in IL]
json.dump({'kaynak':'Ministerio de Vivienda y Agenda Urbana, Valor tasado de la vivienda','cekilme':CEK,'gruplar':{'bie_birimfiyat':ser}},open(K+'birimfiyat.json','w'),ensure_ascii=False,separators=(',',':'))
# --- eğilim: bölge ortalaması €/m², her yılın 2. çeyreği (Haziran)
BI={'01':['04','11','14','18','21','23','29','41'],'02':['22','44','50'],'03':['33'],'04':['07'],'05':['35','38'],'06':['39'],'07':['05','09','24','34','37','40','42','47','49'],'08':['02','13','16','19','45'],'09':['08','17','25','43'],'10':['03','12','46'],'11':['06','10'],'12':['15','27','32','36'],'13':['28'],'14':['30'],'15':['31'],'16':['01','20','48'],'17':['26'],'18':['51'],'19':['52']}
assert sorted(x for v in BI.values() for x in v)==sorted(IL)
s=[]
for (c,ad),v in sorted(C.items()):
    s.append({'kod':'TP.KFE.TR' if c=='00' else 'ES'+c,'ad':'España' if c=='00' else 'ES%s (%s)'%(c,', '.join(IL[x] for x in BI[c])),'veri':[['%d-6'%y,x] for y,x in sorted(v)]})
json.dump({'kaynak':'Ministerio de Vivienda y Agenda Urbana, Valor tasado de la vivienda (€/m²)','cekilme':CEK,'seriler':s},open(K+'kfe.json','w'),ensure_ascii=False,separators=(',',':'))
json.dump({'kaynak':'INE, IRAV (tabla 72975)','ay':'2026-11','oran':2.32,'cekilme':CEK},open(K+'tufe.json','w'),ensure_ascii=False)
json.dump({'kaynak':'Banco de España, BOE-A-2026-26571','kod':'IRPH','ad':'Tipo medio de los préstamos hipotecarios a más de tres años para vivienda libre','cekilme':CEK,'veri':[['30-11-2026',3.373]]},open(K+'faiz.json','w'),ensure_ascii=False)
# --- nüfus
P=pyreadr.read_r('/home/claude/es/nufus/pobmun25.rda')['pobmun25']
nuf={r.cpro+r.cmun:(r.name_ if hasattr(r,'name_') else None,int(r.pob25)) for r in P.itertuples()}
adlar={a+b:c for a,b,c in zip(P.cpro,P.cmun,P['name'])}
top=sum(v[1] for v in nuf.values()); print('nüfus',top)
ilN={}
for k,v in nuf.items(): ilN[k[:2]]=ilN.get(k[:2],0)+v[1]
def guzel(a):
    m=re.match(r"^(.*), (El|La|Los|Las|L'|A|O|Os|As|Els|Les|Sa|Ses|Es|Los|l')$",a)
    return (m[2]+('' if m[2].endswith("'") else ' ')+m[1]) if m else a
json.dump({'kaynak':'INE, relación de municipios (población 2025)','iller':[{'a':IL[c],'k':0,'i':[{'a':guzel(adlar[k]),'m':[]} for k in sorted(adlar,key=lambda k:n(guzel(adlar[k]))) if k[:2]==c]} for c in IL]},open(K+'adres.json','w'),ensure_ascii=False,separators=(',',':'))
# --- suç
T={}
for f in glob.glob('/tmp/claude-tool-results/*/mcp-Fire*.json'):
    j=json.load(open(f)); u=j['metadata'].get('sourceURL','')
    for a in ('1509011','1509012'):
        if a in u: T[a]=j['rawHtml'].replace('\ufeff','').splitlines()[1:]
def al(L):
    o={}
    for l in L:
        p=l.split(';')
        if len(p)==4 and p[1].startswith('I. CRIM') and p[2]=='enero-diciembre 2025' and p[3].strip('"'):
            o.setdefault(p[0].strip(),[]).append(int(p[3].replace('.','')))
    return o
ip,mp=al(T['1509011']),al(T['1509012'])
print(len(ip),len(mp)); json.dump([sorted(ip),sorted(mp)],open('/home/claude/es/adlar.json','w'),ensure_ascii=False,indent=0)
U=ip['Total Nacional'][0]; ulke=U/top*1000; print('ülke oranı',round(ulke,2))
ozel={'alava araba':'01','balears illes':'07','baleares islas':'07','alacant alicante':'03','castello castellon':'12','valencia valencia':'46','a coruna':'15'}
sil={}
for a,v in ip.items():
    b=re.sub(r'^\d+ ','',a); 
    kod=[k for k in IL if n(IL[k])==n(b)]
    if not kod:
        kod=[k for k in IL if any(n(IL[k])==n(x) for x in re.split(r'[/()]',b))] or [ozel[n(b)]] if n(b) in ozel or '/' in b or '(' in b else []
    if kod: sil[kod[0]]=v[0]
    else: print('il eşleşmedi:',a,v)
print('il',len(sil), 'eksik',[IL[k] for k in IL if k not in sil])
def yak(a): return n(guzel(re.sub(r'\(.*?\)','',a)))
harita={}
for k,a in adlar.items():
    for x in {a,*a.split('/')}: harita.setdefault(yak(x),set()).add(k)
smu={};kotu=[]
for a,v in mp.items():
    b=re.sub(r'^\s*-?\s*(Municipio de|Municipio|Localidad de)\s+','',a,flags=re.I); b=re.sub(r'^\d+ ','',b)
    m=re.match(r'^(\d{5}) ',a.strip()); k={m[1]} if m and m[1] in nuf else set()
    if len(k)==1: smu[k.pop()]=v[0]
    else: kotu.append((a,sorted(k)))
print('belediye',len(smu)); print('eşleşmeyen kodlu',[a for a,_ in kotu if re.match(r'\d',a.strip())]); smu['51001']=sil['51']; smu['52001']=sil['52']
for kk,vv in smu.items():
    assert vv<=sil[kk[:2]]
tp={}
for kk,vv in smu.items(): tp[kk[:2]]=tp.get(kk[:2],0)+vv
assert all(tp[x]<=sil[x] for x in tp)
buyuk=[k for k in nuf if nuf[k][1]>20500 and k not in smu]; print('verisi olmayan >20.5k',[(adlar[k],nuf[k][1]) for k in buyuk])
json.dump({'smu':smu,'sil':sil},open('/home/claude/es/suc_ham.json','w'))
def r(x,y): return round(x/y*1000,1)
json.dump({'kaynak':'Portal Estadístico de Criminalidad, Ministerio del Interior','donem':'2025','cekilme':CEK,'ulke':round(ulke,1),
 'iller':{IL[k]:r(v,ilN[k]) for k,v in sil.items()},
 'belediyeler':{IL[k[:2]]+'|'+guzel(adlar[k]):[r(v,nuf[k][1]),v,nuf[k][1]] for k,v in smu.items()}},open(K+'suc.json','w'),ensure_ascii=False,separators=(',',':'))
s=sorted(((r(v,nuf[k][1]),adlar[k]) for k,v in smu.items()));print(s[:4],s[-6:])
# --- sınırlar
t=json.load(open('/home/claude/es/pkt/package/es/municipalities.json')); sc,tr=t['transform']['scale'],t['transform']['translate']
arc=[]
for a in t['arcs']:
    x=y=0;o=[]
    for d in a: x+=d[0];y+=d[1];o.append((x*sc[0]+tr[0],y*sc[1]+tr[1]))
    arc.append(o)
G=list(t['objects'].values()); print({k:len(v['geometries']) for k,v in t['objects'].items()}); g=t['objects']['municipalities']['geometries']; print(g[0]['id'],g[0].get('properties'))
def halka(r):
    o=[]
    for i in r:
        a=arc[i] if i>=0 else arc[~i][::-1]; o+=a[1:] if o else a
    return o
liste=[];atla=0
for q in g:
    if not q.get('arcs'): atla+=1; continue
    ps=[q['arcs']] if q['type']=='Polygon' else q['arcs']
    k=q['id']; 
    if k not in adlar: atla+=1; continue
    hs=[]
    for p in ps:
        pts=halka(p[0]); z=[]
        for lo,la in pts:
            e=(round(la*1000),round(lo*1000))
            if not z or z[-1]!=e: z.append(e)
        if len(z)>3: hs.append([c for e in z for c in e])
    if not hs:
        # çok küçük belediye: yüksek çözünürlük yerine küçük bir kutu
        lo,la=halka(ps[0][0])[0]; hs=[[c for e in ((round(la*1000)-3,round(lo*1000)-3),(round(la*1000)+3,round(lo*1000)-3),(round(la*1000)+3,round(lo*1000)+3),(round(la*1000)-3,round(lo*1000)+3)) for c in e]]
    al_=sum((max(h[0::2])-min(h[0::2]))*(max(h[1::2])-min(h[1::2])) for h in hs)
    liste.append((al_,{'il':IL[k[:2]],'ilce':guzel(adlar[k]),'p':hs}))
liste.sort(key=lambda x:x[0])
eksik=set(adlar)-{q['id'] for q in g}; print('sınırı olmayan',[(k,adlar[k],nuf[k][1]) for k in eksik],'atlanan',atla)
json.dump({'kaynak':'Obra derivada de Divisiones Administrativas, CC BY 4.0 scne.es (IGN), vía es-atlas','olcek':1000,'ilceler':[x[1] for x in liste]},open(K+'ilce.json','w'),ensure_ascii=False,separators=(',',':'))

t=json.load(open('/home/claude/es/pkt/package/es/provinces.json')); sc,tr=t['transform']['scale'],t['transform']['translate']
arc=[]
for a in t['arcs']:
    x=y=0;o=[]
    for d in a: x+=d[0];y+=d[1];o.append((x*sc[0]+tr[0],y*sc[1]+tr[1]))
    arc.append(o)
O=[]
for q in t['objects']['provinces']['geometries']:
    k=q['id']
    if k not in IL: print('il dışı',k,q.get('properties')); continue
    hs=[]
    for p in ([q['arcs']] if q['type']=='Polygon' else q['arcs']):
        z=[]
        for lo,la in halka(p[0]):
            e=(round(la*1000),round(lo*1000))
            if not z or z[-1]!=e: z.append(e)
        if len(z)>3: hs.append([c for e in z for c in e])
    O.append({'il':IL[k],'ilce':IL[k],'p':hs})
assert len(O)==52
json.dump({'kaynak':'Obra derivada de Divisiones Administrativas, CC BY 4.0 scne.es (IGN), vía es-atlas','olcek':1000,'ilceler':O},open(K+'il_sinir.json','w'),ensure_ascii=False,separators=(',',':'))
kod2={k[:2]:k for k in ['01059','02003','03014','04013','05019','06015','07040','08019','09059','10037','11012','12040','13034','14021','15030','16078','17079','18087','19130','20069','21041','22125','23050','24089','25120','26089','27028','28079','29067','30030','31201','32054','33044','34120','35016','36038','37274','38038','39075','40194','41091','42173','43148','44216','45168','46250','47186','48020','49275','50297','51001','52001']}
B={}
for l in liste: B[(l[1]['il'],l[1]['ilce'])]=l[1]['p']
with open('/home/claude/es/merkez.txt','w') as f:
    for k,c in kod2.items():
        h=max(B[(IL[k],guzel(adlar[c]))],key=len); f.write("  ('%s', %.2f, %.2f),\n"%(IL[k],sum(h[0::2])/len(h[0::2])/1000,sum(h[1::2])/len(h[1::2])/1000))
j=json.load(open(K+'suc.json')); print('yüksek',sum(v>j['ulke']*1.2 for v in j['iller'].values()),'düşük',sum(v<j['ulke']*.8 for v in j['iller'].values()),len(j['belediyeler'])); print({k:j['iller'][k] for k in ('Madrid','Barcelona','Málaga','Illes Balears','Jaén','Asturias')})
