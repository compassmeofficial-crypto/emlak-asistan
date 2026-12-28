# Arazi verisi: rakım, eğim, denizin görülme oranı ve yapılaşma. Bir kez üretilir, arazi-veri dalında durur.
#   python3 tool/arazi_veri.py cikti/tr [yapi.parquet]      (rasterio, numpy, scipy, duckdb, gcc gerekir)
# Yükseklik: Copernicus DEM GLO-30 (30 m, binaları ve ağaçları içerir). Yapılar: Overture Maps buildings (ODbL 1.0).
# Çıktı: k/<satır>/<sütun>.bin.gz   harita verisiyle aynı 0,05 derecelik kareler, 60 x 60 hücre (3 saniye, ~90 m).
#   Katmanlar art arda, satır 0 güney, sütun 0 batı, hücre başına bir bayt:
#   rakım farkının düşük ve yüksek baytı (soldaki hücreye göre, int16; satır başında 0'a göre), eğim %, deniz görünen
#   yön sayısı (0-72; 255 deniz), yapı sayısı (en çok 255), yapıların kapladığı alan %.
import ctypes, functools, gzip, json, math, os, subprocess, sys

import numpy as np
from scipy import ndimage

ADIM, N = 20, 60
PAY = 660  # 0,18 derece: 15 km'lik bakış için
KOK = "https://copernicus-dem-30m.s3.amazonaws.com"
BURA = os.path.dirname(os.path.abspath(__file__))


def karolar():
    """Türkiye'nin kareleri: il ve ilçe sınırlarının içi (assets/data/ilce.json)."""
    j = json.load(open(f"{BURA}/../assets/data/ilce.json"))
    o, var = j["olcek"], set()
    for ilce in j["ilceler"]:
        for h in ilce["p"]:
            p = [(h[i] / o, h[i + 1] / o) for i in range(0, len(h) - 1, 2)]
            for (la, lo), (la2, lo2) in zip(p, p[1:] + p[:1]):
                m = max(1, math.ceil(max(abs(la - la2), abs(lo - lo2)) * ADIM * 4))
                for t in range(m):
                    var.add((math.floor((la + (la2 - la) * t / m) * ADIM), math.floor((lo + (lo2 - lo) * t / m) * ADIM)))
            # İçi: karelerin ortasından geçen yatay çizgiyle
            for y in range(math.floor(min(a for a, _ in p) * ADIM), math.floor(max(a for a, _ in p) * ADIM) + 1):
                m = (y + .5) / ADIM
                k = sorted(lo + (m - la) * (lo2 - lo) / (la2 - la) for (la, lo), (la2, lo2) in zip(p, p[1:] + p[:1]) if (la > m) != (la2 > m))
                for a, b in zip(k[::2], k[1::2]):
                    for x in range(math.ceil(a * ADIM - .5), math.floor(b * ADIM - .5) + 1):
                        var.add((y, x))
    return var


@functools.lru_cache(maxsize=70)
def dem(la, lo):
    """1 derecelik yükseklik karosu; yayında yoksa (açık deniz) None."""
    import rasterio
    ad = f"Copernicus_DSM_COG_10_N{la:02d}_00_E{lo:03d}_00_DEM"
    if ad not in dem_listesi():
        return None
    for deneme in range(4):
        try:
            with rasterio.open(f"{KOK}/{ad}/{ad}.tif") as f:
                z = f.read(1)
            assert z.shape == (3600, 3600), z.shape
            return z
        except Exception as e:
            if deneme == 3:
                raise
            print(ad, "yeniden", e, flush=True)


@functools.lru_cache(maxsize=1)
def dem_listesi():
    import urllib.request
    return set(urllib.request.urlopen(KOK + "/tileList.txt", timeout=60).read().decode().split())


def pencere(la, lo):
    """Karo ve çevresindeki PAY: (yükseklik, deniz)."""
    z = np.zeros((10800, 10800), np.float32)
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            d = dem(la + i, lo + j)
            if d is not None:
                z[(1 - i) * 3600:(2 - i) * 3600, (j + 1) * 3600:(j + 2) * 3600] = d
    z = np.ascontiguousarray(z[3600 - PAY:7200 + PAY, 3600 - PAY:7200 + PAY])
    if lo >= 42:
        return z, np.zeros(z.shape, np.uint8)
    # Deniz yüksekliği tam 0 yazılıdır; küçük parçalar (kıyı ovası, havuz) deniz sayılmaz.
    e, n = ndimage.label(z == 0)
    buyuk = np.bincount(e.ravel()) * 744 > 5e6
    buyuk[0] = False
    return z, buyuk[e].astype(np.uint8)


def paketle(r, e, g, s, k):
    """Hepsi N x N, satır 0 güney."""
    f = np.diff(r.astype(np.int32), axis=1, prepend=0).astype(np.int16).view(np.uint16)
    return gzip.compress(b"".join(x.astype(np.uint8).tobytes() for x in (f & 255, f >> 8, e, g, s, k)), 9, mtime=0)


def main(cikti, yapi=None):
    so = "/tmp/arazi.so"
    subprocess.run(["gcc", "-O3", "-march=native", "-ffast-math", "-fopenmp", "-shared", "-fPIC", "-o", so, f"{BURA}/arazi.c", "-lm"], check=True)
    lib = ctypes.CDLL(so)
    kare = karolar()
    print("kare", len(kare), "deneme Bodrum", (740, 548) in kare, "Ankara", (798, 657) in kare, "Van", (770, 868) in kare, flush=True)
    Y = {}
    if yapi:
        import duckdb
        # y, x: 1/1200 derecelik hücre; n: yapı sayısı, a: alan (m2)
        Y = duckdb.sql(f"SELECT y, x, n, a FROM '{yapi}'").fetchnumpy()
        print("yapılı hücre", len(Y["n"]), "yapı", int(Y["n"].sum()), flush=True)
    boy = adet = 0
    dere = sorted({(y // ADIM, x // ADIM) for y, x in kare})
    p = lambda a: a.ctypes.data_as(ctypes.c_void_p)
    for la, lo in dere:
        z, d = pencere(la, lo)
        r, e, g = np.zeros((1200, 1200), np.int16), np.zeros((1200, 1200), np.uint8), np.zeros((1200, 1200), np.uint8)
        lib.hesapla(p(z), p(d), *z.shape, ctypes.c_double(la + 1 + PAY / 3600), PAY, PAY, 1200, p(r), p(e), p(g))
        r, e, g = r[::-1], e[::-1], g[::-1]  # satır 0 güney
        hucre = 92.1 * 92.8 * math.cos(math.radians(la + .5))
        s, k = np.zeros((1200, 1200), np.uint8), np.zeros((1200, 1200), np.uint8)
        if yapi:
            m = (Y["y"] // 1200 == la) & (Y["x"] // 1200 == lo)
            q = Y["y"][m] - la * 1200, Y["x"][m] - lo * 1200
            s[q], k[q] = np.minimum(255, Y["n"][m]), np.minimum(100, np.round(Y["a"][m] / hucre * 100))
        if dem(la, lo) is None:
            print("YÜKSEKLİK YOK", la, lo, sum((a // ADIM, b // ADIM) == (la, lo) for a, b in kare), "kare", flush=True)
            continue
        for y, x in sorted(t for t in kare if (t[0] // ADIM, t[1] // ADIM) == (la, lo)):
            i, j = (y - la * ADIM) * N, (x - lo * ADIM) * N
            q = np.s_[i:i + N, j:j + N]
            m = paketle(r[q], e[q], g[q], s[q], k[q])
            os.makedirs(f"{cikti}/k/{y}", exist_ok=True)
            open(f"{cikti}/k/{y}/{x}.bin.gz", "wb").write(m)
            boy += len(m)
            adet += 1
        gk = g[g < 255]
        print(la, lo, "deniz %", round(100 * (g == 255).mean()), "görüş>0 %", round(100 * (gk > 0).mean()) if gk.size else "-",
              "en yüksek", r.max(), "ort eğim", round(float(e.mean())), flush=True)
    assert adet > 25000, adet
    json.dump({"kaynak": "produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under "
                         "COPERNICUS by the European Union and ESA; all rights reserved. Buildings: © OpenStreetMap contributors, Microsoft, "
                         "Overture Maps Foundation (ODbL 1.0)",
               "hucre": 1 / (ADIM * N), "kare": adet, "yapi": int(Y["n"].sum()) if yapi else 0}, open(f"{cikti}/bilgi.json", "w"), ensure_ascii=False)
    print("kare", adet, "MB", round(boy / 1e6, 1))


if __name__ == "__main__":
    main(*sys.argv[1:])
