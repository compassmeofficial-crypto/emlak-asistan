"""Dart valuation.dart / calculators.dart / matching.dart için Python aynası.
Amaç: mantığı derleyici olmadan senaryolarla doğrulamak."""
import math
from dataclasses import dataclass
from typing import Optional

clamp = lambda v, lo, hi: lo if v < lo else (hi if v > hi else v)

@dataclass
class Subj:
    area: float
    age: Optional[int] = None
    floor: Optional[int] = None
    total: Optional[int] = None
    elev: Optional[bool] = None
    park: Optional[bool] = None

@dataclass
class Comp:
    area: float
    price: float
    dist: float = 0
    days: int = 0
    age: Optional[int] = None
    floor: Optional[int] = None
    total: Optional[int] = None
    elev: Optional[bool] = None
    park: Optional[bool] = None
    @property
    def unit(self): return self.price / self.area

def age_factor(c, s):
    if c is None or s is None: return 1.0
    return 1 + clamp((c - s) / 5 * 0.015, -0.15, 0.15)

def floor_eff(f, t):
    if f is None: return 0
    if f <= 0: return -0.05
    if t is not None and t > 1 and f >= t: return -0.02
    return 0

def elev_eff(f, e):
    if f is None or e is None: return 0
    return -0.04 if (not e and f >= 4) else 0

def park_eff(p): return 0.03 if p is True else 0

def factor(s, c):
    f = (1 + floor_eff(s.floor, s.total)) / (1 + floor_eff(c.floor, c.total))
    e = (1 + elev_eff(s.floor, s.elev)) / (1 + elev_eff(c.floor, c.elev))
    p = (1 + park_eff(s.park)) / (1 + park_eff(c.park))
    return age_factor(c.age, s.age) * f * e * p

def wq(vals, ws, q):
    idx = sorted(range(len(vals)), key=lambda i: vals[i])
    total = sum(ws); cum = 0
    for i in idx:
        cum += ws[i]
        if cum >= q * total - 1e-12: return vals[i]
    return vals[idx[-1]]

def median(xs):
    s = sorted(xs); n = len(s)
    return s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2

def compute(s, comps):
    valid = [c for c in comps if c.area > 0 and c.price > 0]
    if s.area <= 0 or len(valid) < 3: return None
    adj = [c.unit * factor(s, c) for c in valid]
    ws = [(1 / (1 + c.dist)) * math.exp(-c.days / 180) for c in valid]
    n = len(valid)
    lo, mid, hi = (wq(adj, ws, q) * s.area for q in (0.25, 0.5, 0.75))
    mean = sum(adj) / n
    cv = math.sqrt(sum((v - mean) ** 2 for v in adj) / n) / mean
    md = median([c.dist for c in valid]); ma = median([float(c.days) for c in valid])
    conf = round(40 * min(n, 8) / 8 + 30 * clamp(1 - cv / .25, 0, 1)
                 + 15 * clamp(1 - md / 2, 0, 1) + 15 * clamp(1 - ma / 365, 0, 1))
    return dict(low=lo, mid=mid, high=hi, conf=conf, cv=cv)

if __name__ == '__main__':
    # S1: 5 özdeş emsal, 100 m2, 50.000 ₺/m2 -> orta 5.000.000
    s = Subj(100)
    c1 = [Comp(100, 5_000_000, dist=0.2 * i, days=10 * i) for i in range(5)]
    print('S1', compute(s, c1))
    # S2: 2 emsal -> None
    print('S2', compute(s, c1[:2]))
    # S3: yaş düzeltmesi: emsaller 10 yıl eski, aynı fiyat -> +3%
    s3 = Subj(100, age=0)
    c3 = [Comp(100, 5_000_000, age=10) for _ in range(3)]
    print('S3', compute(s3, c3))
    # S4: dağılım: farklı fiyatlar, 8 emsal yakın ve taze
    prices = [4.6, 4.8, 4.9, 5.0, 5.0, 5.1, 5.2, 5.4]
    c4 = [Comp(100, p * 1e6, dist=0.3, days=30) for p in prices]
    print('S4', compute(s, c4))
    # S5: zemin kat öznesi, emsaller orta kat: öznenin değeri %5 düşük
    s5 = Subj(100, floor=0, total=5)
    c5 = [Comp(100, 5_000_000, floor=2, total=5) for _ in range(3)]
    print('S5', compute(s5, c5))
    # S6: asansörsüz 5. kat öznesi, emsal asansörlü 5. kat -> -4%
    s6 = Subj(100, floor=5, total=8, elev=False)
    c6 = [Comp(100, 5_000_000, floor=5, total=8, elev=True) for _ in range(3)]
    print('S6', compute(s6, c6))
    # S7: otoparklı özne, emsal otoparksız -> +3%
    s7 = Subj(100, park=True)
    c7 = [Comp(100, 5_000_000, park=False) for _ in range(3)]
    print('S7', compute(s7, c7))
    # S8: yaş düzeltmesi sınırı: 100 yıl fark -> en çok +15%
    s8 = Subj(100, age=0)
    c8 = [Comp(100, 5_000_000, age=100) for _ in range(3)]
    print('S8', compute(s8, c8))
