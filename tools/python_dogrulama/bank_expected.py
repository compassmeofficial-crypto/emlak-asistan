import math, re
from datetime import date, timedelta
from expected import hav, dart_round
now = date(2026, 12, 18)
def norm(s): return s.replace('İ','i').replace('I','i').replace('ı','i').lower().strip()
def sel(sub, pool):
    out=[]
    for m in pool:
        if m.get('id') is not None and m['id']==sub['id']: continue
        if m['durum'] not in ('satildi','kiralandi'): continue
        if m['islem']!=sub['islem'] or m['tur']!=sub['tur']: continue
        if m['m2']<=0: continue
        kf=m.get('kap'); usedl = kf is None or kf<=0
        price = m['fiyat'] if usedl else kf
        if price<=0: continue
        if sub['m2']>0 and abs(m['m2']-sub['m2'])/sub['m2']>0.35: continue
        d=m.get('tarih') or m['olus']; days=max(0,(now-d).days)
        if days>365: continue
        if sub.get('lat') is not None and m.get('lat') is not None:
            km=hav(sub['lat'],sub['lon'],m['lat'],m['lon']); est=False
        else:
            same = sub['ilce'].strip() and norm(sub['ilce'])==norm(m['ilce']) and norm(sub['il'])==norm(m['il'])
            if not same: continue
            sm = sub['mah'].strip() and norm(sub['mah'])==norm(m['mah'])
            km=0.5 if sm else 2.0; est=True
        if km>3.0: continue
        out.append((km,days,1 if usedl else 0,m['id'],price,est,usedl))
    out.sort(key=lambda x:(x[0],x[1],x[2]))
    return out[:10]
S=dict(id=1,islem='satilik',tur='daire',il='İstanbul',ilce='Kadıköy',mah='Caferağa',m2=100)
def C(id,**k):
    d=dict(id=id,durum='satildi',islem='satilik',tur='daire',il='İstanbul',ilce='Kadıköy',mah='Caferağa',m2=100,fiyat=5_200_000,kap=5_000_000,tarih=date(2026,10,18),olus=date(2026,10,18))
    d.update(k); return d
def show(n, r): print(n, [(round(x[0],3),x[1],x[2],x[3],x[4],x[5],x[6]) for x in r])
show("B1a m2=135", sel(S,[C(10,m2=135)])); show("B1b m2=136", sel(S,[C(10,m2=136)]))
show("B1c m2=65", sel(S,[C(10,m2=65)])); show("B1d m2=64", sel(S,[C(10,m2=64)]))
show("B2a 365g", sel(S,[C(10,tarih=now-timedelta(days=365))])); show("B2b 366g", sel(S,[C(10,tarih=now-timedelta(days=366))]))
show("B3 tie", sel(S,[C(10,kap=None,fiyat=4_800_000), C(11)]))
show("B4 kap=0", sel(S,[C(10,kap=0)]))
show("B5 subj m2=0", sel({**S,'m2':0},[C(10,m2=500)]))
show("B6 tur", sel(S,[C(10,tur='arsa')]))
show("B7 il", sel(S,[C(10,il='Ankara')]))
show("B8a subj mah boş", sel({**S,'mah':''},[C(10)])); show("B8b subj ilçe boş", sel({**S,'ilce':''},[C(10)]))
show("B9 büyük harf", sel({**S,'ilce':'KADIKÖY','mah':'CAFERAĞA'},[C(10)]))
show("B11 olusturma", sel(S,[C(10,tarih=None,olus=now-timedelta(days=100))]))
show("B12 gelecek", sel(S,[C(10,tarih=now+timedelta(days=10))]))
show("B13 boş", sel(S,[]))
Sc={**S,'lat':41.0,'lon':29.0}
show("B14 sıra", sel(Sc,[C(30,lat=41.02,lon=29.0),C(31,lat=41.01,lon=29.0),C(32,lat=41.03,lon=29.0)]))
# bank -> valuation
pool=[C(40),C(41),C(42)]; r=sel(S,pool); show("B15 3 emsal", r)
conf = dart_round(15+30+15*(1-0.5/2)+15*(1-61/365)); print("B15 güven", conf, 15+30+15*(1-0.5/2)+15*(1-61/365))
# latlng
rx=re.compile(r'^\s*(-?\d+(?:\.\d+)?)\s*[,;\s]\s*(-?\d+(?:\.\d+)?)\s*$')
def ll(t):
    m=rx.match(t)
    if not m: return None
    a,b=float(m.group(1)),float(m.group(2))
    return None if (a<35 or a>43 or b<25 or b>45) else (a,b)
for t in ['41.0 29.0','41,0082; 28,9784','35.0, 25.0','34.99, 30','43.0 45.0','43.01 30','41;29',' 41.5 , 30.5 ','','41.0082']: print("LL",repr(t),ll(t))
# csv
def key(s): return re.sub(r'[^a-z0-9]','',norm(s).replace('ş','s').replace('ç','c').replace('ğ','g').replace('ü','u').replace('ö','o').replace('²','2'))
AL={'alan':'alan','m2':'alan','brut':'alan','fiyat':'fiyat','bedel':'fiyat','uzaklik':'km','mesafe':'km','km':'km','gun':'gun','yas':'yas','binayasi':'yas','kat':'kat','toplamkat':'toplam','toplam':'toplam','asansor':'asansor','otopark':'otopark'}
def num(raw):
    s=raw.strip().replace(' ','').replace('₺','').replace('TL','')
    if not s: return None
    if ',' in s: s=s.replace('.','').replace(',','.')
    elif re.fullmatch(r'\d{1,3}(\.\d{3})+',s): s=s.replace('.','')
    try: return float(s)
    except: return None
def bl(raw):
    v=norm(raw)
    if v in ('','?'): return None
    if v in ('1','evet','var','true','e'): return True
    if v in ('0','hayir','yok','false','h'): return False
    return None
def csv(text):
    lines=[l for l in re.split(r'\r?\n',text) if l.strip()]
    if len(lines)<2: return [],['En az bir başlık ve bir veri satırı gerekli.']
    h=lines[0]; sep='\t' if '\t' in h else (';' if ';' in h else ',')
    cols=[AL.get(key(c)) for c in h.split(sep)]
    if 'alan' not in cols or 'fiyat' not in cols: return [],['Başlıkta "alan" ve "fiyat" sütunları bulunamadı.']
    comps=[];errs=[]
    for i,l in enumerate(lines[1:],start=2):
        cells=l.split(sep)
        def cell(n):
            return cells[cols.index(n)] if n in cols and cols.index(n)<len(cells) else ''
        a=num(cell('alan')); p=num(cell('fiyat'))
        if a is None or a<=0 or p is None or p<=0: errs.append(f'Satır {i}: alan veya fiyat okunamadı.'); continue
        rnd=lambda x: None if x is None else dart_round(x)
        comps.append(dict(a=a,p=p,km=num(cell('km')) or 0,gun=rnd(num(cell('gun')) or 0),yas=rnd(num(cell('yas'))),kat=rnd(num(cell('kat'))),top=rnd(num(cell('toplam'))),el=bl(cell('asansor')),pk=bl(cell('otopark'))))
    return comps,errs
for n,t in [("C1",""),("C2","alan;fiyat"),("C3","alan,fiyat,uzaklik\n100,5000000,1.5"),("C4","m²;Bedel;Mesafe;Bina yaşı\n120;6.000.000;2;5"),
 ("C5","alan;fiyat;asansör;otopark\n100;1000000;Evet;1\n100;1000000;Hayır;0\n100;1000000;?;yok\n100;1000000;;var"),
 ("C6","alan;fiyat\r\n100;5.000.000 TL\r\n\r\n90;4.500.000₺\r\n"),("C7","alan;fiyat;kat\n100;5000000"),("C8","alan;fiyat;kat\n100;5000000;-1"),
 ("C9","alan;fiyat;gün\n100;5000000;30,6"),("C10","alan;fiyat;renk\n100;5000000;mavi"),("C11","alan;fiyat\n100;0")]:
    print(n,csv(t))
