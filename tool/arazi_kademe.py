# 3D Türkiye için kademeli arazi (tool/arazi_veri.py çıktısından): her kademede hücre iki katı büyür.
#   python3 tool/arazi_kademe.py arazi/tr ne_10m_land.geojson turkey.gpkg      (numpy, opencv, pillow, shapely)
# Çıktı: p/<kademe 0-6>/<satır>/<sütun>.bin.gz  240 x 240 hücre; kademe k'de hücre 2^k x 3 saniye, kare 2^k x 0,2 derece.
#   Kademe 0 ve 1'de Türkiye'ye değmeyen kareler yazılmaz (uygulama üst kademeden büyütür); açık deniz hiç yazılmaz.
#   Katmanlar: rakım farkının düşük ve yüksek baytı, sınıf (0-72 deniz görünen yön, 253 göl, 254 Türkiye dışı ya da
#   yüksekliği yayımlanmamış kara, 255 deniz), yapıların kapladığı alan %.
#   254'ün rakamı ölçüm değildir: sınırda uçurum görünmesin diye komşu yükseklikten sıfıra yumuşatılır.
#   p/ad.json: iller ve ilçeler [ad, enlem, boylam, basamak 0-3]; p/ad/<enlem>/<boylam>.json: 1 derecelik karede köy ve mahalleler.
# Türkiye dışındaki kara Natural Earth'ten (kamu malı); göller ve adlar OpenStreetMap'ten (ODbL 1.0).
import collections, glob, gzip, json, math, os, sqlite3, sys

import cv2
import numpy as np
import shapely
from PIL import Image, ImageDraw
from shapely.geometry import Polygon

N, KARE, SON = 60, 240, 6
# Kapsam, kademe 6 hücreleriyle hizalı: enlem 32-44,8; boylam 19,2-51,2
G, B, K, D = 32.0, 19.2, 44.8, 51.2
Image.MAX_IMAGE_PIXELS = None


def oku(f):
    p = np.frombuffer(gzip.decompress(open(f, "rb").read()), np.uint8).reshape(6, N, N)
    return np.cumsum((p[0].astype(np.uint16) | (p[1].astype(np.uint16) << 8)).view(np.int16), axis=1).astype(np.int16), p[3], p[5]


def main(kok, kara, gpkg):
    h, w = round((K - G) * 600), round((D - B) * 600)
    print("kademe 1", h, w, flush=True)
    r1, c1, y1 = np.zeros((h, w), np.int16), np.full((h, w), 255, np.uint8), np.zeros((h, w), np.uint8)
    X = lambda q: [((a - B) * 600, (b - G) * 600) for a, b in q]
    c1[kara_maske(kara, G, B, w, h, 600)] = 254
    # Türkiye sınırı (yaklaşık 1 km pay ile): dışındaki dağlar boyanmaz.
    j = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/data/ilce.json")))
    m = Image.new("1", (w, h))
    d = ImageDraw.Draw(m)
    for x in j["ilceler"]:
        for q in x["p"]:
            p = Polygon([(q[i + 1] / 1000, q[i] / 1000) for i in range(0, len(q) - 1, 2)]).buffer(0.008)
            for t in getattr(p, "geoms", [p]):
                d.polygon(X(t.exterior.coords), fill=1)
    tr = np.asarray(m)
    for f in glob.glob(kok + "/k/*/*.bin.gz"):
        a = f.split("/")
        y, x = int(a[-2]), int(a[-1][:-7])
        r, g, yp = oku(f)
        kara_ = g != 255
        n = kara_.reshape(30, 2, 30, 2).sum((1, 3))
        ort = lambda v: np.where(kara_, v, 0).reshape(30, 2, 30, 2).sum((1, 3)) / np.maximum(n, 1)
        q = np.s_[y * 30 - round(G * 600):y * 30 - round(G * 600) + 30, x * 30 - round(B * 600):x * 30 - round(B * 600) + 30]
        s = np.where(n >= 2, np.round(ort(g.astype(int))), 255)
        dis = ~tr[q] & (s != 255)
        s[dis] = 254
        c1[q], r1[q], y1[q] = s, np.where(s > 72, 0, np.round(ort(r.astype(int)))), np.where(s > 72, 0, np.round(ort(yp.astype(int))))
    # Göller
    m = Image.new("1", (w, h))
    d = ImageDraw.Draw(m)
    c = sqlite3.connect(f"file:{gpkg}?mode=ro", uri=True)
    n = 0
    for (b,) in c.execute("SELECT geom FROM gis_osm_water_a_free WHERE fclass IN ('water','reservoir')"):
        g = shapely.from_wkb(b[8 + (0, 32, 48, 48, 64)[(b[3] >> 1) & 7]:])
        if g.area < 1e-4:
            continue
        n += 1
        for p in getattr(g, "geoms", [g]):
            d.polygon(X(p.exterior.coords), fill=1)
            for ic in p.interiors:
                d.polygon(X(ic.coords), fill=0)
    c1[np.asarray(m) & (c1 <= 72)] = 253
    print("göl", n, "Türkiye hücresi", int((c1 <= 72).sum()), "dışı", int((c1 == 254).sum()), flush=True)

    # Yüksekliği olmayan kara: komşudan yumuşayarak alçalır.
    k8 = c1.reshape(h // 8, 8, w // 8, 8) <= 253
    n8 = k8.sum((1, 3)).astype(np.float32)
    t8 = np.where(k8, r1.reshape(h // 8, 8, w // 8, 8), 0).sum((1, 3)).astype(np.float32)
    bul = lambda v: cv2.GaussianBlur(v, (0, 0), 7)
    A, T = bul(n8), bul(t8)
    dolgu = cv2.resize(T / np.maximum(A, 1e-3) * np.clip(A / 26, 0, 1), (w, h), interpolation=cv2.INTER_LINEAR)
    z = c1 == 254
    r1[z] = np.maximum(dolgu, 0)[z].astype(np.int16)
    del k8, dolgu, z

    ince(kok, c1, r1, tr)
    r, s, yp = r1.astype(np.float32), c1, y1.astype(np.float32)
    for k in range(1, SON + 1):
        if k > 1:
            H, W = s.shape[0] // 2, s.shape[1] // 2
            q = lambda v: v.reshape(H, 2, W, 2).swapaxes(1, 2).reshape(H, W, 4)
            S, R, Yy = q(s), q(r), q(yp)
            t = S <= 72
            nt = t.sum(2)
            ort = lambda v, t=t, nt=nt: np.where(t, v, 0).sum(2) / np.maximum(nt, 1)
            yeni = np.where(nt >= 2, np.round(ort(S.astype(np.float32))), np.where((S == 255).sum(2) >= 2, 255, np.where((S == 253).sum(2) >= 2, 253, 254)))
            tepe = np.where(t, R, -999).max(2)
            diger = (S == 253) | (S == 254)
            # Doruklar ortalamada erimesin diye yarı yarıya en yüksek hücreyle karıştırılır.
            r = np.where(yeni <= 72, 0.55 * ort(R) + 0.45 * tepe, np.where(yeni < 255, ort(R, diger, diger.sum(2)), 0)).astype(np.float32)
            yp = np.where(yeni <= 72, ort(Yy), 0).astype(np.float32)
            s = yeni.astype(np.uint8)
        ol = 1200 / 2 ** k
        g, b, S, R, Yy = G, B, s, r, yp
        if k >= 4:  # uzaktan bakınca çevredeki ülkeler de görünür
            g, b = 25.6, 0.0
            H, W = round(32 * ol), round(64 * ol)
            S = np.where(kara_maske(kara, g, b, W, H, ol), 254, 255).astype(np.uint8)
            R, Yy = np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)
            z = np.s_[round((G - g) * ol):round((G - g) * ol) + s.shape[0], round((B - b) * ol):round((B - b) * ol) + s.shape[1]]
            S[z], R[z], Yy[z] = s, r, yp
        y0, x0 = round(g * ol), round(b * ol)
        boy = 0
        for y in range(y0 // KARE, (y0 + S.shape[0] - 1) // KARE + 1):
            for x in range(x0 // KARE, (x0 + S.shape[1] - 1) // KARE + 1):
                k3 = [np.full((KARE, KARE), v, np.float32) for v in (255, 0, 0)]
                a0, a1 = max(y * KARE, y0), min((y + 1) * KARE, y0 + S.shape[0])
                c0, c2 = max(x * KARE, x0), min((x + 1) * KARE, x0 + S.shape[1])
                for hedef, v in zip(k3, (S, R, Yy)):
                    hedef[a0 - y * KARE:a1 - y * KARE, c0 - x * KARE:c2 - x * KARE] = v[a0 - y0:a1 - y0, c0 - x0:c2 - x0]
                if (k3[0] == 255).all() or (k == 1 and not (k3[0] <= 253).any()):
                    continue
                boy += yaz(kok, k, y, x, *k3)
        print("kademe", k, S.shape, "MB", round(boy / 1e6, 1), "en yüksek", int(r.max()), flush=True)
    adlar(kok, c)


def kara_maske(kara, g, b, w, h, ol):
    m = Image.new("1", (w, h))
    d = ImageDraw.Draw(m)
    X = lambda q: [((x - b) * ol, (y - g) * ol) for x, y in q]
    for f in json.load(open(kara))["features"]:
        j = f["geometry"]
        for p in j["coordinates"] if j["type"] == "MultiPolygon" else [j["coordinates"]]:
            if len(p[0]) > 3:
                d.polygon(X(p[0]), fill=1)
                for ic in p[1:]:
                    d.polygon(X(ic), fill=0)
    return np.asarray(m)


def yaz(kok, k, y, x, s, r, yp):
    f = np.diff(np.round(r).astype(np.int32), axis=1, prepend=0).astype(np.int16).view(np.uint16)
    b = gzip.compress(b"".join(v.astype(np.uint8).tobytes() for v in (f & 255, f >> 8, s, np.round(yp))), 9, mtime=0)
    os.makedirs(f"{kok}/p/{k}/{y}", exist_ok=True)
    open(f"{kok}/p/{k}/{y}/{x}.bin.gz", "wb").write(b)
    return len(b)


def ince(kok, c1, r1, tr):
    """Kademe 0: özgün kareler 4 x 4 birleştirilir."""
    boy = n = 0
    kareler = {(int(a[-2]) // 4, int(a[-1][:-7]) // 4) for a in (f.split("/") for f in glob.glob(kok + "/k/*/*.bin.gz"))}
    for y, x in sorted(kareler):
        a, b = y * 120 - round(G * 600), x * 120 - round(B * 600)
        z = np.s_[a:a + 120, b:b + 120]
        iki = lambda v: v.repeat(2, 0).repeat(2, 1)
        us, ur, ut = iki(c1[z]), iki(r1[z]), iki(tr[z])
        s, r, yp = us.copy(), ur.copy(), np.zeros((KARE, KARE), np.uint8)
        for i in range(4):
            for j in range(4):
                f = f"{kok}/k/{y * 4 + i}/{x * 4 + j}.bin.gz"
                if os.path.exists(f):
                    q = np.s_[i * N:(i + 1) * N, j * N:(j + 1) * N]
                    r[q], s[q], yp[q] = oku(f)
        s[~ut & (s != 255)] = 254
        d = (us == 253) & (s != 255)
        s[d] = 253
        r[s == 255] = 0
        d = (s == 253) | (s == 254)
        r[d] = ur[d]
        yp[s > 72] = 0
        boy += yaz(kok, 0, y, x, s, r, yp)
        n += 1
    print("kademe 0", n, "kare, MB", round(boy / 1e6, 1), flush=True)


def adlar(kok, c):
    L = []
    for b, sinif, nufus, ad in c.execute("SELECT geom, fclass, population, name FROM gis_osm_places_free WHERE name IS NOT NULL AND fclass IN "
                                         "('city','national_capital','town','suburb','village','island')"):
        g = shapely.from_wkb(b[8 + (0, 32, 48, 48, 64)[(b[3] >> 1) & 7]:])
        L.append((sinif, nufus or 0, ad.strip(), round(g.y, 4), round(g.x, 4)))
    il = sorted((x for x in L if x[0] in ("city", "national_capital")), key=lambda x: -x[1])
    ilce = sorted((x for x in L if x[0] == "town"), key=lambda x: -x[1])
    out = [[ad, la, lo, 0 if n < 20 else 1] for n, (_, _, ad, la, lo) in enumerate(il)]
    out += [[ad, la, lo, 2 if n < 250 else 3] for n, (_, _, ad, la, lo) in enumerate(ilce)]
    json.dump(out, open(f"{kok}/p/ad.json", "w"), ensure_ascii=False, separators=(",", ":"))
    var = {(a, round(la, 1), round(lo, 1)) for a, la, lo, _ in out}
    kare = collections.defaultdict(list)
    for s, n, ad, la, lo in sorted((x for x in L if x[0] in ("suburb", "village", "island")), key=lambda x: (-x[1], x[2])):
        ad = ad.removesuffix(" Mahallesi")
        if (ad, round(la, 1), round(lo, 1)) not in var:
            var.add((ad, round(la, 1), round(lo, 1)))
            kare[math.floor(la), math.floor(lo)].append([ad, la, lo])
    for (y, x), v in kare.items():
        os.makedirs(f"{kok}/p/ad/{y}", exist_ok=True)
        json.dump(v, open(f"{kok}/p/ad/{y}/{x}.json", "w"), ensure_ascii=False, separators=(",", ":"))
    print("ad", len(out), "köy ve mahalle", sum(map(len, kare.values())), "en büyük", max(len(v) for v in kare.values()))


if __name__ == "__main__":
    main(*sys.argv[1:])
