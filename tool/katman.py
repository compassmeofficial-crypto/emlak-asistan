# 3D haritanın çizgileri, sokakları, binaları ve yer adları (OpenStreetMap, ODbL 1.0; Geofabrik GeoPackage'ından).
#   python3 tool/katman.py arazi/tr turkey.gpkg [adımlar] [bina.py çıktısı]      (numpy, shapely)
# Çıktı (arazi/tr/p altında):
#   c/<kademe 0-6>/<satır>/<sütun>.gz  yollar, demiryolları, akarsular; tool/arazi_kademe.py kareleriyle aynı (2^k x 0,2 derece)
#   t/<satır>/<sütun>.gz               0,05 derecelik karede sokaklar (1.0.13'ten sonra)
#   b/<satır>/<sütun>.gz               aynı karede binalar ve yükseklikleri (biçimi: tool/bina.py)
#   s/<satır>/<sütun>.gz               1.0.12 için: sokaklar ve OpenStreetMap binaları bir arada
#     int16 (küçük uçlu) dizi: tür, nokta sayısı, ilk noktanın x ve y'si, sonra farklar. Karenin kenarı 16384.
#     Tür 90 bina: sayı bina adedidir, her bina 6 değer (köşe x, y ve iki kenar vektörü).
#   n/<satır>/<sütun>.json.gz          0,05 derecelik karede mekânlar: [ad, enlem, boylam, grup]
#   yer/<enlem>/<boylam>.json.gz       1 derecelik karede doğal yerler ve önemli yapılar: [ad, enlem, boylam, tür, en uzak ölçek]
#   yer.json.gz                        uzaktan da görünenler
# Askeri alanlar, cezaevleri ve kameralar bilerek alınmaz.
import collections, gzip, json, math, os, re, shutil, sqlite3, sys

import numpy as np
import shapely

Q = 16384
YOL = {"motorway": 1, "trunk": 2, "primary": 3, "secondary": 4, "tertiary": 5, "unclassified": 6,
       "motorway_link": 11, "trunk_link": 11, "primary_link": 11, "secondary_link": 11, "tertiary_link": 11}
SOKAK = {"residential": 20, "living_street": 20, "service": 21, "pedestrian": 22, "footway": 23, "path": 23, "steps": 23, "cycleway": 23,
         "track": 24, "track_grade1": 24, "track_grade2": 24, "track_grade3": 24, "track_grade4": 24, "track_grade5": 24, "busway": 20}
RAY = {"rail": 30, "subway": 31, "tram": 31, "light_rail": 31, "narrow_gauge": 30, "funicular": 31}
SU = {"river": 40, "canal": 41, "stream": 42, "drain": 43}
YASAK = re.compile(r"asker|kışla|jandarma|komutanlı|military|garnizon|cezaevi|nato\b|mühimmat|radar|orduevi|harp ok|savunma üni|süvari|subay|astsubay|piyade|topçu|tugay|alay komut|poligon", re.I)


def geo(b):
    return b[8 + (0, 32, 48, 48, 64)[(b[3] >> 1) & 7]:]


def oku(c, tablo, sutun, kosul):
    r = c.execute(f"SELECT geom, {sutun} FROM {tablo} WHERE {kosul}").fetchall()
    return shapely.from_wkb([geo(x[0]) for x in r]), [x[1:] for x in r]


def parcala(G, S, kare):
    """Çizgileri karelere böler: (satır, sütun) -> [(tür, noktalar)]."""
    out = collections.defaultdict(list)
    G, no = shapely.get_parts(G, return_index=True)
    S = np.asarray(S)[no]
    b = shapely.bounds(G)
    y0, y1 = np.floor(b[:, 1] / kare).astype(int), np.floor(b[:, 3] / kare).astype(int)
    x0, x1 = np.floor(b[:, 0] / kare).astype(int), np.floor(b[:, 2] / kare).astype(int)
    tek = (y0 == y1) & (x0 == x1)
    P, ind = shapely.get_coordinates(G, return_index=True)
    uc = np.searchsorted(ind, np.arange(len(G) + 1))
    for i in np.flatnonzero(tek):
        out[y0[i], x0[i]].append((S[i], P[uc[i]:uc[i + 1]]))
    # Komşu kareye taşanlar kesilir; ek yerinde boşluk kalmasın diye kare biraz geniş tutulur.
    e = kare * 0.004
    ys, xs, no = [], [], []
    for i in np.flatnonzero(~tek):
        for y in range(y0[i], y1[i] + 1):
            for x in range(x0[i], x1[i] + 1):
                ys.append(y), xs.append(x), no.append(i)
    if no:
        ys, xs, no = map(np.asarray, (ys, xs, no))
        k = shapely.intersection(G[no], shapely.box(xs * kare - e, ys * kare - e, (xs + 1) * kare + e, (ys + 1) * kare + e))
        for g, y, x, i in zip(k, ys, xs, no):
            for p in shapely.get_parts(g):
                if p.geom_type == "LineString" and len(p.coords) > 1:
                    out[y, x].append((S[i], shapely.get_coordinates(p)))
    return out


def dizi(P, y, x, kare):
    return np.round((P - (x * kare, y * kare)) / kare * Q).astype(np.int32)


def cizgi(L, y, x, kare):
    o = []
    for s, P in sorted(L, key=lambda a: -a[0]):
        p = dizi(P, y, x, kare)
        p = p[np.r_[True, (np.diff(p, axis=0) != 0).any(1)]]
        for i in range(0, len(p) - 1, 4000):
            q = p[i:i + 4001]
            if len(q) > 1:
                o += [np.array([s, len(q)]), q[0], np.clip(np.diff(q, axis=0), -32768, 32767).ravel()]
    return o


def yaz(yol, o):
    if not o:
        return 0
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    b = gzip.compress(np.concatenate(o).astype("<i2").tobytes(), 9, mtime=0)
    open(yol, "wb").write(b)
    return len(b)


def jyaz(yol, v):
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    open(yol, "wb").write(gzip.compress(json.dumps(v, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0))


def main(kok, gpkg, adim="cns", bina=None):  # c: çizgiler, n: adlar, s: sokaklar (s ve t), b: binalar
    kok += "/p"
    for d in adim + ("y" if "n" in adim else "") + ("t" if "s" in adim else ""):
        shutil.rmtree(f"{kok}/{'yer' if d == 'y' else d}", ignore_errors=True)
    c = sqlite3.connect(f"file:{gpkg}?mode=ro", uri=True)
    if "b" in adim:
        binalar(kok, c, bina)
        if adim == "b":
            return
    v = lambda d: "fclass IN (" + ",".join(f"'{k}'" for k in d) + ")"

    W, A = oku(c, "gis_osm_waterways_free", "fclass, name", v(SU))
    # Akarsuyun önemi: aynı adlı ve bağlantılı parçaların toplam uzunluğu (km)
    km = shapely.length(W) * 97
    toplam, grup = km.copy(), collections.defaultdict(list)
    for i, a in enumerate(A):
        if a[1] and a[0] in ("river", "stream"):
            grup[a[1].strip()].append(i)
    akarsu = []
    for ad, no in grup.items():
        no = np.array(no)
        p = shapely.get_parts(shapely.union_all(shapely.buffer(W[no], 0.02, quad_segs=2)))
        j, i = shapely.STRtree(p).query(W[no], predicate="intersects")
        for q in range(len(p)):
            n = no[np.unique(j[i == q])]
            t = km[n].sum()
            toplam[n] = t
            akarsu.append((ad, t, n))
    su = np.array([SU[a[0]] for a in A])
    if "n" in adim:
        adlar(kok, c, W, akarsu)
    if "c" in adim:
        cizgiler(kok, c, v, W, su, toplam)
    del W, akarsu, grup
    if "s" in adim:
        sokaklar(kok, c, v)


def cizgiler(kok, c, v, W, su, toplam):
    G, A = oku(c, "gis_osm_roads_free", "fclass", v(YOL))
    Gs, As = [G], [np.array([YOL[a[0]] for a in A])]
    G, A = oku(c, "gis_osm_railways_free", "fclass", v(RAY))
    Gs.append(G), As.append(np.array([RAY[a[0]] for a in A]))
    boy_ = [np.zeros(len(g)) for g in Gs]
    Gs.append(W), As.append(su), boy_.append(toplam)
    G, S, T = np.concatenate(Gs), np.concatenate(As), np.concatenate(boy_)
    irmak, yol, ray = (S >= 40), (S < 20), (S >= 30) & (S < 40)
    # kademe: en önemsiz yol türü, akarsuyun en az uzunluğu
    kural = [(6, 0), (5, 4), (4, 14), (3, 45), (2, 120), (2, 200), (1, 330)]
    for k, (y_, s_) in enumerate(kural):
        kare = 0.2 * 2 ** k
        m = (yol & ((S <= y_) | ((S == 11) & (k < 2)))) | (ray & ((k < 1) | ((S == 30) & (k < 5)))) | (irmak & (T >= s_) & ((S != 43) | (k < 1)))
        g = shapely.simplify(G[m], 2 ** k * 0.00018, preserve_topology=False)
        var = ~shapely.is_empty(g)
        t = 0
        for (y, x), L in parcala(g[var], S[m][var], kare).items():
            t += yaz(f"{kok}/c/{k}/{y}/{x}.gz", cizgi(L, y, x, kare))
        print("çizgi", k, int(m.sum()), "MB", round(t / 1e6, 1), flush=True)


def yasak_alan(c):
    """Askeri alanlar: içlerindeki sokak ve bina çizilmez."""
    G, _ = oku(c, "gis_osm_landuse_a_free", "fclass", "fclass='military'")
    return shapely.STRtree(shapely.make_valid(G))


def binalar(kok, c, bina):
    agac = yasak_alan(c)
    n = at = boy = 0
    for y in sorted(os.listdir(bina + "/b"), key=int):
        for f in sorted(os.listdir(f"{bina}/b/{y}")):
            x = int(f[:-3])
            b = np.frombuffer(gzip.decompress(open(f"{bina}/b/{y}/{f}", "rb").read()), "<i2").reshape(-1, 7)
            o = (b[:, :2] + (b[:, 2:4] + b[:, 4:6]) / 2) / Q
            k = np.zeros(len(b), bool)
            if len(agac.query(shapely.box(x * .05, int(y) * .05, (x + 1) * .05, (int(y) + 1) * .05))):
                k[agac.query(shapely.points((x + o[:, 0]) * .05, (int(y) + o[:, 1]) * .05), predicate="intersects")[0]] = True
            n, at = n + len(b), at + int(k.sum())
            os.makedirs(f"{kok}/b/{y}", exist_ok=True)
            m = gzip.compress(b[~k].tobytes(), 9, mtime=0)
            open(f"{kok}/b/{y}/{f}", "wb").write(m)
            boy += len(m)
    print("bina", n, "askeri alanda, alınmadı", at, "MB", round(boy / 1e6, 1), flush=True)


def sokaklar(kok, c, v):
    agac = yasak_alan(c)
    kare = 0.05
    G, A = oku(c, "gis_osm_roads_free", "fclass", v(SOKAK))
    S = np.array([SOKAK[a[0]] for a in A])
    del A
    m = np.ones(len(G), bool)
    m[agac.query(shapely.point_on_surface(G), predicate="intersects")[0]] = False
    print("askeri alanda sokak", int((~m).sum()), flush=True)
    G, S = G[m], S[m]
    L = parcala(shapely.simplify(G, 0.00002, preserve_topology=False), S, kare)
    del G
    print("sokak", len(S), "kare", len(L), flush=True)
    B = collections.defaultdict(list)
    n = 0
    im = c.execute("SELECT geom FROM gis_osm_buildings_a_free")
    while r := im.fetchmany(300000):
        g = shapely.from_wkb([geo(x[0]) for x in r])
        k = np.ones(len(g), bool)
        k[agac.query(shapely.centroid(g), predicate="intersects")[0]] = False
        g = g[k]
        m = shapely.centroid(g)
        cx, cy = shapely.get_x(m), shapely.get_y(m)
        # Enlem ve boylam farkı köşeleri bozmasın diye yerel ölçekte dikdörtgene oturtulur.
        kk = np.cos(np.radians(cy))
        P, ind = shapely.get_coordinates(g, return_index=True)
        P[:, 0] = (P[:, 0] - cx[ind]) * kk[ind]
        P[:, 1] -= cy[ind]
        d = shapely.oriented_envelope(shapely.multipoints(P, indices=ind))
        ok = shapely.get_type_id(d) == 3
        # Sur ya da avlu gibi içi boş büyük şekiller dolu bina gibi çizilmesin (alan, derece kare; 1e-10 yaklaşık 1,2 m2)
        zarf = shapely.area(d)
        ok &= (zarf < 1.5e-7) | (shapely.area(g) * kk > 0.4 * zarf)
        q = shapely.get_coordinates(d[ok]).reshape(-1, 5, 2)[:, :3]
        q[:, :, 0] = q[:, :, 0] / kk[ok, None] + cx[ok, None]
        q[:, :, 1] += cy[ok, None]
        y, x = np.floor(cy[ok] / kare).astype(int), np.floor(cx[ok] / kare).astype(int)
        z = np.round((q - np.stack([x, y], 1)[:, None] * kare) / kare * Q).astype(np.int32)
        z[:, 2] -= z[:, 1]
        z[:, 1] -= z[:, 0]
        s = np.lexsort((x, y))
        kes = np.flatnonzero(np.diff(y[s]) | np.diff(x[s])) + 1
        for a in np.split(s, kes):
            B[y[a[0]], x[a[0]]].append(z[a].reshape(-1, 6))
        n += int(ok.sum())
    print("bina", n, flush=True)
    t = 0
    for y, x in set(L) | set(B):
        o = cizgi(L.get((y, x), []), y, x, kare)
        yaz(f"{kok}/t/{y}/{x}.gz", o)
        if (y, x) in B:
            b = np.concatenate(B[y, x])
            b = b[np.lexsort((b[:, 0], b[:, 1] // 256))]
            for i in range(0, len(b), 30000):
                q = b[i:i + 30000]
                o += [np.array([90, len(q)]), np.clip(q, -32768, 32767).ravel()]
        t += yaz(f"{kok}/s/{y}/{x}.gz", o)
    print("sokak ve bina MB", round(t / 1e6, 1), flush=True)


GRUP = {
    "yeme": "restaurant cafe fast_food bar pub biergarten food_court",
    "market": "supermarket convenience bakery butcher greengrocer beverages kiosk marketplace",
    "alisveris": "clothes furniture_shop mobile_phone_shop jeweller doityourself shoe_shop optician department_store stationery florist gift_shop "
                 "bookshop computer_shop sports_shop toy_shop garden_centre outdoor_shop beauty_shop hairdresser mall bicycle_shop general",
    "saglik": "pharmacy hospital clinic dentist doctors veterinary chemist nursing_home",
    "egitim": "school university college kindergarten library",
    "konaklama": "hotel motel guesthouse hostel chalet camp_site caravan_site alpine_hut",
    "kultur": "museum theatre cinema arts_centre attraction archaeological ruins castle fort monument memorial battlefield artwork viewpoint "
              "theme_park zoo lighthouse windmill water_mill",
    "spor": "sports_centre stadium swimming_pool fitness_centre pitch golf_course ice_rink sports_hall",
    "resmi": "police post_office town_hall courthouse fire_station community_centre public_building embassy consulate",
    "banka": "bank atm", "park": "park playground picnic_site dog_park", "arac": "car_wash car_dealership car_rental travel_agent laundry",
}


def adlar(kok, c, W, akarsu):
    kare, yer = collections.defaultdict(list), []
    n = collections.Counter()
    agac = yasak_alan(c)
    yasak = lambda la, lo: len(agac.query(shapely.Point(lo, la), predicate="intersects")) > 0

    def ekle(ad, la, lo, tur, esik):
        ad = (ad or "").strip()
        if not ad or YASAK.search(ad) or len(ad) > 60 or (tur not in ("dag", "nehir", "gol", "ada", "havaalani") and yasak(la, lo)):
            return
        x = [ad, round(la, 4), round(lo, 4), tur, esik]
        n[tur] += 1
        if esik > 200:
            yer.append(x)
        else:
            kare[math.floor(la), math.floor(lo)].append(x)

    # Su yüzeyleri
    G, A = oku(c, "gis_osm_water_a_free", "fclass, name", "name IS NOT NULL AND fclass IN ('water','reservoir')")
    P = shapely.point_on_surface(G)
    son = {}
    for p, g, a in zip(P, shapely.area(G) * 9540, A):
        k = (a[1].strip(), round(p.y, 0), round(p.x, 0))
        if g > 0.01 and g > son.get(k, (0,))[0]:
            son[k] = g, p
    for (ad, _, _), (g, p) in son.items():
        ekle(ad, p.y, p.x, "gol", 4600 if g > 1000 else 900 if g > 60 else 300 if g > 12 else 90 if g > 1 else 30)
    # Akarsular: her kareye bir ad
    for ad, t, no in akarsu:
        esik = 1100 if t > 700 else 600 if t > 300 else 250 if t > 100 else 80 if t > 20 else 25
        adim = 1.5 if esik > 200 else 0.5 if esik > 30 else 0.25
        en = {}
        for g in W[no]:
            p = g.interpolate(0.5, normalized=True)
            k = (p.y // adim, p.x // adim)
            if g.length > en.get(k, (0,))[0]:
                en[k] = g.length, p
        for _, p in en.values():
            ekle(ad, p.y, p.x, "nehir", esik)
    # Zirveler: yüksekliğe göre seyreltilir
    G, A = oku(c, "gis_osm_natural_free", "name", "name IS NOT NULL AND name != '' AND fclass IN ('peak','volcano')")
    Z = []
    f = {}
    for p, a in zip(G, A):
        y, x = math.floor(p.y * 5), math.floor(p.x * 5)
        if (y, x) not in f:
            d = f"{kok}/0/{y}/{x}.bin.gz"
            f[y, x] = None
            if os.path.exists(d):
                b = np.frombuffer(gzip.decompress(open(d, "rb").read()), np.uint8)[:2 * 57600].reshape(2, 240, 240)
                f[y, x] = np.cumsum((b[0].astype(np.uint16) | (b[1].astype(np.uint16) << 8)).view(np.int16), axis=1).astype(np.int16)
        if f[y, x] is not None:
            i, j = min(239, int((p.y * 5 - y) * 240)), min(239, int((p.x * 5 - x) * 240))
            Z.append((int(f[y, x][max(0, i - 2):i + 3, max(0, j - 2):j + 3].max()), a[0].split(";")[0], p))
    dolu = [set(), set(), set(), set()]
    for h, ad, p in sorted(Z, key=lambda z: -z[0]):
        esik = 14
        for d, (adim, e) in zip(dolu, ((2.0, 700), (0.7, 260), (0.25, 90), (0.08, 32))):
            k = (p.y // adim, p.x // adim)
            if k not in d:
                d.add(k)
                esik = max(esik, e)
        ekle(f"{ad} {h} m", p.y, p.x, "dag", 2600 if h > 4500 and "Küçük" not in ad else esik)
    G, A = oku(c, "gis_osm_places_a_free", "name", "name IS NOT NULL AND fclass='island'")
    for p, g, a in zip(shapely.point_on_surface(G), shapely.area(G) * 9540, A):
        ekle(a[0], p.y, p.x, "ada", 300 if g > 15 else 100 if g > 1 else 35)

    def ikisi(nokta, alan, kosul, tur, esik):
        gor = set()
        for t in (alan, nokta):
            if t:
                G, A = oku(c, t, "name", f"name IS NOT NULL AND name != '' AND {kosul}")
                for p, a in zip(shapely.point_on_surface(G), A):
                    k = (a[0], round(p.y, 2), round(p.x, 2))
                    if k not in gor:
                        gor.add(k)
                        ekle(a[0], p.y, p.x, tur, esik)
    I = lambda s: "fclass IN (" + ",".join(f"'{x}'" for x in s.split()) + ")"
    poi, poia, tr, tra = "gis_osm_pois_free", "gis_osm_pois_a_free", "gis_osm_transport_free", "gis_osm_transport_a_free"
    ikisi(tr, tra, I("airport"), "havaalani", 240)
    ikisi(None, poia, I("hospital"), "hastane", 22)
    ikisi(None, poia, I("university"), "universite", 34)
    ikisi("gis_osm_traffic_free", "gis_osm_traffic_a_free", I("marina"), "marina", 45)
    ikisi("gis_osm_traffic_free", "gis_osm_traffic_a_free", I("dam"), "baraj", 60)
    ikisi("gis_osm_traffic_free", None, I("waterfall"), "selale", 40)
    ikisi(poi, poia, I("mall"), "avm", 18)
    ikisi(poi, poia, I("museum"), "muze", 15)
    ikisi(poi, poia, I("castle fort"), "kale", 45)
    ikisi(None, poia, I("archaeological"), "antik", 45)
    ikisi(None, poia, I("stadium"), "stadyum", 14)
    ikisi(tr, None, I("railway_station"), "gar", 24)
    ikisi(None, tra, I("bus_station"), "otogar", 22)
    ikisi(tr, tra, I("ferry_terminal"), "iskele", 24)
    ikisi("gis_osm_natural_free", "gis_osm_natural_a_free", I("beach"), "plaj", 20)
    ikisi("gis_osm_natural_free", None, I("cave_entrance"), "magara", 24)
    for (y, x), v in kare.items():
        jyaz(f"{kok}/yer/{y}/{x}.json.gz", sorted(v, key=lambda a: -a[4]))
    jyaz(f"{kok}/yer.json.gz", sorted(yer, key=lambda a: -a[4]))
    print("ad", dict(n), "uzak", len(yer), flush=True)

    # Bütün mekânlar
    kare, gor, n = collections.defaultdict(list), set(), collections.Counter()
    ters = {f: g for g, s in GRUP.items() for f in s.split()}

    def mekan(t, d):
        G, A = oku(c, t, "name, fclass", "name IS NOT NULL AND name != '' AND " + v_(d))
        for p, (ad, f) in zip(shapely.point_on_surface(G), A):
            ad = ad.strip()
            k = (ad, round(p.y, 3), round(p.x, 3))
            if k in gor or YASAK.search(ad) or len(ad) > 60 or yasak(p.y, p.x):
                continue
            gor.add(k)
            n[d[f]] += 1
            kare[math.floor(p.y * 20), math.floor(p.x * 20)].append([ad, round(p.y, 5), round(p.x, 5), d[f]])
    v_ = lambda d: "fclass IN (" + ",".join(f"'{k}'" for k in d) + ")"
    for t in (poia, poi):
        mekan(t, ters)
    ibadet = {**dict.fromkeys("muslim muslim_sunni muslim_shia".split(), "cami"), "jewish": "havra", **dict.fromkeys(
        "christian christian_orthodox christian_catholic christian_protestant christian_anglican christian_evangelical christian_lutheran".split(), "kilise")}
    for t in ("gis_osm_pofw_a_free", "gis_osm_pofw_free"):
        mekan(t, ibadet)
    mekan(tr, dict.fromkeys("bus_stop taxi railway_station tram_stop bus_station ferry_terminal railway_halt".split(), "ulasim"))
    mekan("gis_osm_traffic_free", {"fuel": "akaryakit"})
    mekan("gis_osm_traffic_a_free", {"fuel": "akaryakit"})
    for (y, x), v in kare.items():
        jyaz(f"{kok}/n/{y}/{x}.json.gz", v)
    print("mekân", sum(n.values()), dict(n), flush=True)


if __name__ == "__main__":
    main(*sys.argv[1:])
