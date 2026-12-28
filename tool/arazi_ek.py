# arazi_veri.py'nin eksiklerini tamamlar: GLO-30'da yayımlanmayan karolar GLO-90'dan (90 m) hesaplanır, 3D harita için
# Türkiye'nin çevresinin yüksekliği çıkarılır. Bir kez çalıştırılır.
#   python3 tool/arazi_ek.py cikti yapi.parquet      (rasterio, numpy, duckdb)
# Çıktı: tr/k/...            Türkiye'nin eksik kareleri (arazi_veri.py ile aynı biçim)
#        3/<enlem>_<boylam>  yakın çevre, 1 derecede 1200 x 1200;  12/...  uzak çevre, 300 x 300  (int16, sağa fark, gzip)
import concurrent.futures, gzip, math, os, sys, urllib.request

import numpy as np

from arazi_veri import ADIM, N, karolar, paketle

KOK = "https://copernicus-dem-90m.s3.amazonaws.com"
EKSIK = [(39, 44), (40, 43), (40, 44), (41, 43)]
YAKIN = [(a, b) for a in range(34, 42) for b in range(23, 30)] + [(a, b) for a in (34, 35) for b in (32, 33, 34)] + \
        [(a, b) for a in (35, 36) for b in (35, 36)]
UZAK = [(a, b) for a in range(26, 52) for b in range(17, 53)]


def oku(la, lo, n, liste):
    import rasterio
    ad = f"Copernicus_DSM_COG_30_N{la:02d}_00_E{lo:03d}_00_DEM"
    if ad not in liste:
        return None
    for deneme in range(4):
        try:
            with rasterio.open(f"{KOK}/{ad}/{ad}.tif") as f:
                assert f.count == 1
                z = f.read(1, out_shape=(n, n), resampling=rasterio.enums.Resampling.average)
            return np.round(z).astype(np.int16)[::-1]  # satır 0 güney
        except Exception as e:
            if deneme == 3:
                raise
            print(ad, "yeniden", e, flush=True)


def yaz(yol, z):
    f = np.diff(z.astype(np.int32), axis=1, prepend=0).astype(np.int16).view(np.uint16)
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    open(yol, "wb").write(gzip.compress((f & 255).astype(np.uint8).tobytes() + (f >> 8).astype(np.uint8).tobytes(), 9, mtime=0))


def main(cikti, yapi):
    import duckdb
    liste = set(urllib.request.urlopen(KOK + "/tileList.txt", timeout=60).read().decode().split())
    print("yayında", len(liste), [t for t in EKSIK if f"Copernicus_DSM_COG_30_N{t[0]:02d}_00_E{t[1]:03d}_00_DEM" not in liste], "yok", flush=True)
    kare = [t for t in karolar() if (t[0] // ADIM, t[1] // ADIM) in EKSIK]
    Y = duckdb.sql(f"SELECT y, x, n, a FROM '{yapi}' WHERE x >= 43 * 1200 AND y >= 39 * 1200").fetchnumpy()
    for la, lo in EKSIK:
        z = np.zeros((1202, 1202), np.float32)
        for i in (-1, 0, 1):  # kenar eğimi için komşu karolar
            for j in (-1, 0, 1):
                d = oku(la + i, lo + j, 1200, liste)
                if d is None:
                    print("yok", la + i, lo + j, flush=True)
                    continue
                ys = {-1: (0, -1), 0: (slice(1, 1201), slice(None)), 1: (1201, 0)}[i]
                xs = {-1: (0, -1), 0: (slice(1, 1201), slice(None)), 1: (1201, 0)}[j]
                z[ys[0], xs[0]] = d[ys[1], xs[1]]
        kx, ky = 111320 / 1200 * math.cos(math.radians(la + .5)), 110574 / 1200
        gx = ((z[2:, 2:] + 2 * z[1:-1, 2:] + z[:-2, 2:]) - (z[2:, :-2] + 2 * z[1:-1, :-2] + z[:-2, :-2])) / (8 * kx)
        gy = ((z[2:, 2:] + 2 * z[2:, 1:-1] + z[2:, :-2]) - (z[:-2, 2:] + 2 * z[:-2, 1:-1] + z[:-2, :-2])) / (8 * ky)
        r, e = z[1:-1, 1:-1].astype(np.int16), np.minimum(250, np.round(np.hypot(gx, gy) * 100))
        s, k = np.zeros((1200, 1200)), np.zeros((1200, 1200))
        m = (Y["y"] // 1200 == la) & (Y["x"] // 1200 == lo)
        q = Y["y"][m] - la * 1200, Y["x"][m] - lo * 1200
        s[q], k[q] = np.minimum(255, Y["n"][m]), np.minimum(100, np.round(Y["a"][m] / (kx * ky) * 100))
        adet = 0
        for y, x in (t for t in kare if (t[0] // ADIM, t[1] // ADIM) == (la, lo)):
            q = np.s_[(y - la * ADIM) * N:(y - la * ADIM + 1) * N, (x - lo * ADIM) * N:(x - lo * ADIM + 1) * N]
            os.makedirs(f"{cikti}/tr/k/{y}", exist_ok=True)
            open(f"{cikti}/tr/k/{y}/{x}.bin.gz", "wb").write(paketle(r[q], e[q], np.zeros((N, N)), s[q], k[q]))
            adet += 1
        print(la, lo, "kare", adet, "en yüksek", r.max(), "ort eğim", round(float(e.mean()), 1), "yapı", int(s.sum()), flush=True)

    def is_(t):
        n, la, lo = t
        z = oku(la, lo, n, liste)
        if z is not None:
            yaz(f"{cikti}/{3600 // n}/{la}_{lo}.bin.gz", z)
        return z is not None
    with concurrent.futures.ThreadPoolExecutor(12) as h:
        print("yakın", sum(h.map(is_, [(1200, *t) for t in YAKIN])), "uzak", sum(h.map(is_, [(300, *t) for t in UZAK])), flush=True)


if __name__ == "__main__":
    main(*sys.argv[1:])
