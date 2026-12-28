# Deniz manzarası: 2. ve 5. kattan, binalar hesaba katılarak. Bina yüksekliklerinin çoğu tahmindir.
#   python3 tool/manzara.py arazi/tr [ara klasör]      (rasterio, numpy, scipy, gcc; arazi_veri.py, arazi_kademe.py ve bina.py çıktısı üstüne)
# Çıktı: p/g/<kademe 0-6>/<satır>/<sütun>.gz  240 x 240 hücre, iki katman art arda (2. kat, 5. kat): denizin göründüğü yön sayısı
#   (0-72, hücredeki evlerin ortancası). Karelerin yeri arazi_kademe.py ile aynıdır; hiç deniz görünmeyen kare yazılmaz.
import ctypes, glob, gzip, math, os, subprocess, sys, time

import numpy as np
from scipy import ndimage

import arazi_veri as A

F, PAY, KAT = 6, A.PAY, (4.5, 13.5)  # göz yerden: 2. kat, 5. kat
BY, BX, H, W = 41984, 29952, 9664, 21504  # bütün ülke, 3 saniyelik hücre; kademe 6'ya hizalı


def kare0(kok, y, x):
    f = f"{kok}/p/0/{y}/{x}.bin.gz"
    if not os.path.exists(f):
        return None
    p = np.frombuffer(gzip.decompress(open(f, "rb").read()), np.uint8).reshape(-1, 240, 240)
    return p[3], p[4]


def binalar(kok, la, lo):
    """[la - 0,2; la + 1,2] içindeki binalar: orta (derece), yarım kenarlar (derece), boy (m). lib/turkiye_uc.dart UcYapilar ile aynı kural."""
    out, k = [], .05 / 16384
    yog, ort = np.zeros((1920, 1920), np.uint8), np.zeros((1920, 1920), np.uint8)
    y0, x0 = la * 5 - 1, lo * 5 - 1
    for i in range(8):
        for j in range(8):
            q = kare0(kok, y0 + i, x0 + j)
            if q:
                yog[i * 240:i * 240 + 240, j * 240:j * 240 + 240], ort[i * 240:i * 240 + 240, j * 240:j * 240 + 240] = q
    for y in range(la * 20 - 4, la * 20 + 24):
        for x in range(lo * 20 - 4, lo * 20 + 24):
            f = f"{kok}/p/b/{y}/{x}.gz"
            if not os.path.exists(f):
                continue
            v = np.frombuffer(gzip.decompress(open(f, "rb").read()), "<i2").reshape(-1, 7).astype(np.float64)
            u, w = v[:, 2:4] * k / 2, v[:, 4:6] * k / 2
            bo, e = x * .05 + v[:, 0] * k + u[:, 0] + w[:, 0], y * .05 + v[:, 1] * k + u[:, 1] + w[:, 1]
            alan = 4 * abs(u[:, 0] * w[:, 1] - u[:, 1] * w[:, 0]) * 111320 * math.cos(math.radians(la + .5)) * 110574
            s, c = ((e * 1200).astype(int) - y0 * 240).clip(0, 1919), ((bo * 1200).astype(int) - x0 * 240).clip(0, 1919)
            yg, o = yog[s, c], ort[s, c]
            oyn = ((((v[:, 0] + v[:, 1]).astype(np.int64) * 7919) & 3) * .75)
            t = np.where(o == 9, 7.5 + oyn, np.where(alan < 45, 3, np.where(alan > 1500, 9 + oyn, np.where(
                alan < 130, np.where(yg > 28, 9, 5) + oyn, np.where(yg > 28, 14.5, np.where(yg > 14, 10.5, 7)) + oyn))))
            h = v[:, 6]
            b = np.where(h > 0, h / 10, np.where(h < 0, -h * 3 + .6, t))
            b[(alan > 4000) & (b > 40)] = 14
            out.append(np.column_stack([e, bo, u, w, b]))
    return np.concatenate(out) if out else np.zeros((0, 7))


def karo(lib, kok, la, lo):
    """1 derece: (2, 1200, 1200), satır 0 güney; deniz 255."""
    z, d = A.pencere(la, lo)
    if not d.any():
        return None
    h, w = z.shape
    v = binalar(kok, la, lo)
    ust, sol = la + 1 + PAY / 3600, lo - PAY / 3600
    p = lambda a: a.ctypes.data_as(ctypes.c_void_p)
    g = np.zeros((h * F, w * F), np.uint8)
    s = 3600 * F
    b = np.column_stack([(v[:, 1] - sol) * s, (ust - v[:, 0]) * s, v[:, 2] * s, -v[:, 3] * s, v[:, 4] * s, -v[:, 5] * s]).astype(np.float32)
    boy = np.clip(np.round(v[:, 6] * 2), 1, 255).astype(np.uint8)
    lib.bas(p(b), p(boy), ctypes.c_int64(len(v)), p(g), h * F, w * F)
    # Uydu yüksekliği binaların erimiş hâlini de içerir; zemin için çıkarılır.
    ort = np.empty((h, w), np.float32)
    for i in range(0, h, 492):
        q = g[i * F:(i + 492) * F]
        ort[i:i + 492] = q.reshape(len(q) // F, F, w, F).mean((1, 3), dtype=np.float32) * .5
    kara = d == 0
    z = np.where(kara, np.maximum(z - ndimage.gaussian_filter(ort, 1.0), .5), 0).astype(np.float32)
    r, c = (ust - v[:, 0]) * 3600, (v[:, 1] - sol) * 3600
    i, j = np.floor((r - PAY) / 3).astype(int), np.floor((c - PAY) / 3).astype(int)
    m = (i >= 0) & (j >= 0) & (i < 1200) & (j < 1200)
    n = i[m] * 1200 + j[m]
    sira = np.argsort(n, kind="stable")
    ev = np.column_stack([r[m], c[m]])[sira].astype(np.float32)
    ilk = np.concatenate([[0], np.cumsum(np.bincount(n, minlength=1200 * 1200))]).astype(np.int64)
    out = np.zeros((2, 1200, 1200), np.uint8)
    kat = np.array(KAT)
    ev = np.ascontiguousarray(ev) if len(ev) else np.zeros((1, 2), np.float32)
    lib.hesapla(p(z), p(d), p(g), h, w, ctypes.c_double(ust), PAY, 1200, p(ev), p(ilk), p(kat), p(out))
    return out[:, ::-1]


def derle():
    so = "/tmp/manzara.so"
    subprocess.run(["gcc", "-O3", "-march=native", "-ffast-math", "-fopenmp", "-shared", "-fPIC", "-o", so, f"{A.BURA}/manzara.c", "-lm"], check=True)
    return ctypes.CDLL(so)


def main(kok, ara):
    lib = derle()
    os.makedirs(ara, exist_ok=True)
    dere = sorted({(y // A.ADIM, x // A.ADIM) for y, x in A.karolar() if x // A.ADIM < 42})
    D = np.full((2, H, W), 255, np.uint8)
    for la, lo in dere:
        f, t = f"{ara}/{la}_{lo}.npy", time.time()
        if os.path.exists(f):
            o = np.load(f)
        else:
            o = karo(lib, kok, la, lo)
            o = np.zeros((2, 1200, 1200), np.uint8) if o is None else o
            np.save(f, o)
            q = o[:, o[0] < 255]
            print(la, lo, "görünen %", [round(100 * float((x > 0).mean()), 1) for x in q] if q.size else "-", "yüksek %",
                  [round(100 * float((x >= 23).mean()), 1) for x in q] if q.size else "-", round(time.time() - t), "sn", flush=True)
        y, x = la * 1200 - BY, lo * 1200 - BX
        D[:, y:y + 1200, x:x + 1200] = o
    A.dem.cache_clear()
    adet = boy = 0
    for k in range(7):
        n, h, w = 1 << k, H >> k, W >> k
        T = np.empty((2, h, w), np.uint8)
        for q in range(2):
            for i in range(0, h, 151):  # bellek yetsin diye şerit şerit
                a = D[q][i * n:(i + 151) * n].reshape(-1, n, w, n)
                var = (a != 255).sum((1, 3), dtype=np.int32)
                top = np.where(a != 255, a, 0).sum((1, 3), dtype=np.int32)
                T[q][i:i + 151] = np.where(var > 0, np.round(top / np.maximum(var, 1)), 0)
        oy, ox = BY >> k, BX >> k
        for y in range(oy // 240, (oy + h - 1) // 240 + 1):
            for x in range(ox // 240, (ox + w - 1) // 240 + 1):
                c = np.zeros((2, 240, 240), np.uint8)
                a0, a1, b0, b1 = max(oy, y * 240), min(oy + h, y * 240 + 240), max(ox, x * 240), min(ox + w, x * 240 + 240)
                c[:, a0 - y * 240:a1 - y * 240, b0 - x * 240:b1 - x * 240] = T[:, a0 - oy:a1 - oy, b0 - ox:b1 - ox]
                if not c.any():
                    continue
                os.makedirs(f"{kok}/p/g/{k}/{y}", exist_ok=True)
                m = gzip.compress(c.tobytes(), 9, mtime=0)
                open(f"{kok}/p/g/{k}/{y}/{x}.gz", "wb").write(m)
                adet += 1
                boy += len(m)
    print("kare", adet, "MB", round(boy / 1e6, 1))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "/tmp/manzara")
