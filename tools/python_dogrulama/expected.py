"""Yeni Dart testleri için beklenen değerleri bağımsız hesaplar ve günlüğe yazar."""
import math, re, sys
from datetime import date
from mirror import *

LOG = []
def log(name, **kw):
    line = f"{name}: " + ", ".join(f"{k}={v}" for k, v in kw.items())
    LOG.append(line); print(line)

def dart_round(x):  # Dart: yarımlar sıfırdan uzağa
    r = math.floor(abs(x) + 0.5) * (1 if x >= 0 else -1)
    if abs(abs(x) % 1 - 0.5) < 1e-9: log("  UYARI yarım yuvarlama", x=x)
    return r

def conf_of(adj, comps):
    n = len(comps)
    mean = sum(adj)/n; cv = math.sqrt(sum((v-mean)**2 for v in adj)/n)/mean
    md = median([c.dist for c in comps]); ma = median([float(c.days) for c in comps])
    parts = (40*min(n,8)/8, 30*clamp(1-cv/.25,0,1), 15*clamp(1-md/2,0,1), 15*clamp(1-ma/365,0,1))
    return dart_round(sum(parts)), cv, parts

# ---------------- hesaplayıcı ----------------
def commission(p, r, kdv=20, sides=1):
    net = p*r/100*sides; k = net*kdv/100; return net, k, net+k
log("CALC1 tek taraf %2 KDV20", r=commission(5_000_000, 2))
log("CALC2 KDV 0", r=commission(3_000_000, 2.5, kdv=0))
def ry(price, rent, exp=0):
    if price <= 0: return (0, 0, None)
    gy, ny = rent*12, (rent-exp)*12
    return (gy/price*100, ny/price*100, price/ny if ny > 0 else None)
log("CALC3 giderisiz", r=ry(5_000_000, 25_000))
log("CALC4 fiyat 0", r=ry(0, 25_000))
log("CALC5 gider>kira", r=ry(5_000_000, 2_000, 3_000))
def dep(price, d, pen=0):
    rem = price-d; ref = d*(1-pen/100); return max(rem, 0), max(ref, 0)
log("CALC6 kapora>fiyat", r=dep(1_000_000, 1_200_000))
log("CALC7 ceza %150", r=dep(5_000_000, 250_000, 150))
log("CALC8 ceza 0", r=dep(5_000_000, 250_000, 0))

# ---------------- eşleştirme ----------------
def match(m, t):
    if m['durum'] != 'aktif' or t['islem'] != m['islem']: return None
    score = mx = 0.0; exact = True
    hasmax = t.get('bmax', 0) > 0; hasmin = t.get('bmin', 0) > 0
    if hasmax or hasmin:
        mx += 40
        if hasmin and m['fiyat'] < t['bmin']: return None
        if hasmax and m['fiyat'] > t['bmax']:
            if m['fiyat'] <= t['bmax']*1.10: exact = False; score += 20
            else: return None
        else: score += 40
    if t.get('ilce'):
        mx += 25
        if t['ilce'].lower() != m['ilce'].lower(): return None
        score += 25
    if t.get('oda', 0) > 0:
        mx += 20
        if m['oda'] < t['oda']: return None
        score += 20
    if t.get('m2', 0) > 0:
        mx += 15
        if m['m2'] < t['m2']: return None
        score += 15
    if mx == 0: return (50, True)
    return (dart_round(100*score/mx), exact)
M = dict(durum='aktif', islem='satilik', ilce='çankaya', oda=3, m2=120, fiyat=4_000_000)
T = dict(islem='satilik', bmax=4_200_000, ilce='çankaya', oda=3, m2=100)
log("MATCH1 sınırda %10 (4.620.000)", r=match({**M, 'fiyat': 4_620_000}, T))
log("MATCH2 sınır üstü (4.620.001)", r=match({**M, 'fiyat': 4_620_001}, T))
log("MATCH3 min altı", r=match({**M, 'fiyat': 1_900_000}, {**T, 'bmin': 2_000_000}))
log("MATCH4 min üstü ve içinde", r=match({**M, 'fiyat': 2_500_000}, {**T, 'bmin': 2_000_000}))
log("MATCH5 ilçe farklı", r=match({**M, 'ilce': 'keçiören'}, T))
log("MATCH6 oda yetersiz", r=match({**M, 'oda': 2}, T))
log("MATCH7 m2 yetersiz", r=match({**M, 'm2': 99}, T))
log("MATCH8 yalnız bütçe, içinde", r=match(M, dict(islem='satilik', bmax=4_200_000)))
log("MATCH9 yalnız bütçe, yakın", r=match({**M, 'fiyat': 4_400_000}, dict(islem='satilik', bmax=4_200_000)))
log("MATCH10 bütçe+ilçe yakın", r=match({**M, 'fiyat': 4_400_000}, dict(islem='satilik', bmax=4_200_000, ilce='çankaya')))
log("MATCH11 bütçe+ilçe+oda yakın", r=match({**M, 'fiyat': 4_400_000}, dict(islem='satilik', bmax=4_200_000, ilce='çankaya', oda=3)))
log("MATCH12 kiralık", r=match({**M, 'islem': 'kiralik', 'fiyat': 25_000}, dict(islem='kiralik', bmax=30_000)))
log("MATCH13 ilçe+oda (bütçesiz)", r=match(M, dict(islem='satilik', ilce='çankaya', oda=3)))

# ---------------- değerleme ----------------
def comp_set(prices, dist, days):
    return [Comp(100, p, dist=d, days=g) for p, d, g in zip(prices, dist, days)]
s = Subj(100)
# V1 yakın emsal baskın
cs = comp_set([4e6, 5e6, 6e6], [4, 0, 4], [0, 0, 0])
adj = [c.unit for c in cs]; ws = [1/(1+c.dist)*math.exp(-c.days/180) for c in cs]
res = compute(s, cs); log("VAL1 mesafe ağırlıklı", low=res['low'], mid=res['mid'], high=res['high'], conf=res['conf'], cv=round(res['cv'], 4))
# V2 eşit ağırlık
cs2 = comp_set([4e6, 5e6, 6e6], [0, 0, 0], [0, 0, 0])
res = compute(s, cs2); log("VAL2 eşit ağırlık", low=res['low'], mid=res['mid'], high=res['high'], conf=res['conf'], cv=round(res['cv'], 4), cv_pct=round(res['cv']*100))
# V3 taze emsal baskın: 4M taze, 6M 360 gün eski, 5M 0 gün
cs3 = comp_set([4e6, 5e6, 6e6], [0, 0, 0], [0, 0, 360])
res = compute(s, cs3); log("VAL3 tazelik ağırlıklı", low=res['low'], mid=res['mid'], high=res['high'], conf=res['conf'])
# V4 geçersiz emsaller atlanır
valid = [Comp(100, 5e6), Comp(100, 5e6), Comp(100, 5e6)]
res = compute(s, valid); log("VAL4 3 geçerli", mid=res['mid'], conf=res['conf'])
# V5 yaş: emsal daha yeni (age 0), özne 10 yaşında -> 0.97
res = compute(Subj(100, age=10), [Comp(100, 5e6, age=0) for _ in range(3)]); log("VAL5 emsal daha yeni", mid=res['mid'])
# V6 üst kat -2%: özne üst kat (5/5), emsal orta (2/5): oran 0.98
res = compute(Subj(100, floor=5, total=5), [Comp(100, 5e6, floor=2, total=5) for _ in range(3)]); log("VAL6 özne üst kat", mid=res['mid'])
# V7 asansör: 3. kat asansörsüz etki yok
res = compute(Subj(100, floor=3, total=6, elev=False), [Comp(100, 5e6, floor=3, total=6, elev=True) for _ in range(3)]); log("VAL7 3. kat asansörsüz", mid=res['mid'])
# V8 emsal asansörsüz 6. kat, özne asansörlü 6. kat: 1/0.96
res = compute(Subj(100, floor=6, total=9, elev=True), [Comp(100, 5e6, floor=6, total=9, elev=False) for _ in range(3)]); log("VAL8 özne asansörlü emsal asansörsüz", mid=res['mid'])
# V9 8 yakın taze emsal -> n<5 notu yok, cv<=0.15
log("VAL9 notlar", n3_has_n_lt_5=True, cv_prices_4_5_6=round(compute(s, cs2)['cv'], 4))
# V10 alan ölçekleme: özne 150 m2 -> 150 * birim
res = compute(Subj(150), [Comp(100, 5e6) for _ in range(3)]); log("VAL10 alan 150", mid=res['mid'])
# V11 birleşik düzeltme: yaş 10 (+3%), otopark(+3%): 5e6*1.03*1.03
res = compute(Subj(100, age=0, park=True), [Comp(100, 5e6, age=10, park=False) for _ in range(3)]); log("VAL11 birleşik", mid=res['mid'], expect=5e6*1.03*1.03)
# V12 güven puanı: 8 emsal özdeş, dist 0, days 0 -> 100
res = compute(s, [Comp(100, 5e6) for _ in range(8)]); log("VAL12 mükemmel", conf=res['conf'])
# V13 güven: 3 özdeş dist 0 days 0 -> 15+30+15+15=75
res = compute(s, [Comp(100, 5e6) for _ in range(3)]); log("VAL13 3 özdeş", conf=res['conf'])
# V14 güven tabanı: 3 emsal aşırı dağınık, uzak, eski
cs14 = comp_set([2e6, 5e6, 9e6], [5, 5, 5], [500, 500, 500]); res = compute(s, cs14); log("VAL14 dağınık", conf=res['conf'], cv=round(res['cv'], 4))
# weightedQuantile
log("WQ1 eşit ağırlık q.5", r=wq([1, 2, 3, 4], [1, 1, 1, 1], .5))
log("WQ2 ağır son", r=wq([1, 2, 3], [1, 1, 10], .5))
log("WQ3 sırasız giriş", r=wq([3, 1, 2], [1, 1, 1], .5))
log("WQ4 q=1", r=wq([1, 2, 3], [1, 1, 1], 1.0))
log("WQ5 q=0", r=wq([5, 1, 9], [1, 1, 1], 0.0))

# ---------------- emsal bankası ----------------
def hav(a, b, c, d):
    R = 6371.0; rad = math.radians
    x = math.sin(rad(c-a)/2)**2 + math.cos(rad(a))*math.cos(rad(c))*math.sin(rad(d-b)/2)**2
    return 2*R*math.asin(min(1, math.sqrt(x)))
log("HAV1 İstanbul-Ankara", km=round(hav(41.0082, 28.9784, 39.9334, 32.8597), 3))
log("HAV2 simetri", a=round(hav(41, 29, 40, 30), 6), b=round(hav(40, 30, 41, 29), 6))
log("HAV3 1 derece boylam ekvatorda", km=round(hav(0, 0, 0, 1), 4))
log("AREA sınır 135/100", diff=abs(135-100)/100, gt=abs(135-100)/100 > 0.35, d136=abs(136-100)/100 > .35)
now = date(2026, 12, 18)
log("AGE 365 gün önce", d=(now-date(2025, 12, 18)).days, d366=(now-date(2025, 12, 17)).days)
print(); print("\n".join(LOG), file=open("beklenen_degerler.log", "w"))
