# OpenStreetMap ülke dosyasından (Geofabrik, ODbL 1.0) kendi çevre verimizi üretir.
#   python3 tool/harita_veri.py turkey-latest.osm.pbf cikti/tr [overture-tr.ndjson.gz]
# Overture dosyası verilirse okul, sağlık, eczane, market, park, plaj, kafe-restoran, banka ve ATM'ler süzülerek eklenir (overture_birlestir.py).
# Çıktı: k/<satır>/<sütun>.json   0,05 derecelik kareler. Her karede kendi noktaları, 1,1 km pay ve
#                                 10 km içindeki kıyı çizgisi vardır; uygulama tek dosya indirir.
#        tumu.ndjson.gz           seçilen bütün yerler tek dosyada (ileride kullanmak için)
#        bilgi.json               tarih ve sayılar
# osmium-tool gerekir. Sayılar beklenenin altındaysa hata verir, eski veri yayında kalır.
import collections, gzip, json, math, os, subprocess, sys

ADIM = 20  # 1/0,05
PAY, KIYI = 1100, 10500
ANAHTAR = ["amenity", "healthcare", "shop", "office", "craft", "tourism", "leisure", "historic"]
DEGER = {
    "railway": {"station", "halt", "tram_stop", "subway_entrance"},
    "highway": {"bus_stop"},
    "public_transport": {"station"},
    "aeroway": {"aerodrome", "terminal", "helipad"},
    "natural": {"beach"},
    "emergency": {"ambulance_station"},
}
YERLESIM = ["city", "town", "village", "suburb", "neighbourhood", "quarter", "hamlet", "borough"]
# Emlakçıya yararı olmayan, sayısı çok sokak donanımı.
ATLA = {"bench", "waste_basket", "waste_disposal", "parking_space", "bicycle_parking", "hunting_stand",
        "swimming_pool", "garden", "picnic_table", "grit_bin", "firepit", "yes", "no", "vacant"}


def calistir(*a):
    print("+", " ".join(a), flush=True)
    subprocess.run(a, check=True)


def etiketler(p):
    out = []
    for k in ANAHTAR:
        v = p.get(k)
        if v and v not in ATLA:
            out.append(f"{k}={v}")
    for k, izin in DEGER.items():
        if p.get(k) in izin:
            out.append(f"{k}={p[k]}")
    return out


def noktalar(g):
    if g["type"] == "Point":
        yield g["coordinates"]
        return
    yigin = [g.get("coordinates")]
    while yigin:
        x = yigin.pop()
        if x and isinstance(x[0], (int, float)):
            yield x
        else:
            yigin.extend(x or [])


def kimlik(i):
    # Kapalı yol hem çizgi (w5) hem alan (a10) olarak gelir; ikisi aynı nesnedir.
    if i[0] == "a":
        n = int(i[1:])
        return f"{'r' if n % 2 else 'w'}{n // 2}"
    return i


def metre(la1, lo1, la2, lo2):
    return math.hypot((la1 - la2) * 110574, (lo1 - lo2) * 111320 * math.cos(math.radians(la1)))


def kare(la, lo):
    return math.floor(la * ADIM + 1e-9), math.floor(lo * ADIM + 1e-9)


def kareler(la, lo, pay):
    de = pay / 110574
    db = pay / (111320 * math.cos(math.radians(la)))
    a, b = kare(la - de, lo - db), kare(la + de, lo + db)
    for y in range(a[0], b[0] + 1):
        for x in range(a[1], b[1] + 1):
            yield y, x


def yaz(cikti, yerler, kk, tarih, ov, sayi):
    """Kareleri, tumu.ndjson.gz ve bilgi.json dosyalarını yazar. kk: kare -> kıyı çizgileri."""
    kn = collections.defaultdict(list)
    for v in yerler.values():
        for k in kareler(v[2], v[3], PAY):
            kn[k].append(v)
    boy = 0
    enb = (0, None)
    for k in kn.keys() | kk.keys():
        sozluk = {}
        n = [[[sozluk.setdefault(t, len(sozluk)) for t in e], ad, round(la * 1e5), round(lo * 1e5)]
             for e, ad, la, lo in sorted(kn.get(k, ()), key=lambda v: (v[2], v[3]))]
        d = f"{cikti}/k/{k[0]}"
        os.makedirs(d, exist_ok=True)
        m = json.dumps({"e": list(sozluk), "n": n, "k": [c for c in kk.get(k, ()) if len(c) > 2]},
                       ensure_ascii=False, separators=(",", ":")).encode()
        open(f"{d}/{k[1]}.json", "wb").write(m)
        boy += len(m)
        enb = max(enb, (len(m), k))
    with gzip.open(f"{cikti}/tumu.ndjson.gz", "wt", encoding="utf-8", compresslevel=9) as f:
        for i, (e, ad, la, lo) in sorted(yerler.items()):
            f.write(json.dumps([i, e, ad, la, lo], ensure_ascii=False, separators=(",", ":")) + "\n")
    kareS = len(kn.keys() | kk.keys())
    json.dump({"kaynak": "© OpenStreetMap contributors (ODbL 1.0), Geofabrik; Overture Maps Foundation; Foursquare OS Places (Apache-2.0)", "tarih": tarih,
               "overture": ov, "adim": 1 / ADIM,
               "yer": len(yerler), "kare": kareS, "sayilar": dict(sayi.most_common())},
              open(f"{cikti}/bilgi.json", "w"), ensure_ascii=False, separators=(",", ":"))
    print("kare", kareS, "toplam MB", round(boy / 1e6, 1), "en büyük", enb, "tarih", tarih)


def main(girdi, cikti, en_az, overture=None):
    os.makedirs(cikti, exist_ok=True)
    ara, satir = cikti + ".pbf", cikti + ".geojsonseq"
    calistir("osmium", "tags-filter", "--overwrite", "-o", ara, girdi,
             *["nwr/" + k for k in ANAHTAR], *[f"nwr/{k}={','.join(sorted(v))}" for k, v in DEGER.items()],
             "w/natural=coastline", "n/place=" + ",".join(YERLESIM))
    calistir("osmium", "export", "--overwrite", "-f", "geojsonseq", "-x", "print_record_separator=false",
             "--add-unique-id=type_id", "-o", satir, ara)

    yerler, kiyi, yerlesim = {}, {}, []
    for l in open(satir, encoding="utf-8"):
        f = json.loads(l)
        p, g, i = f["properties"], f["geometry"], kimlik(str(f["id"]))
        if g["type"] == "Point" and p.get("place") in YERLESIM and p.get("name"):
            yerlesim.append((p["name"], p["place"], g["coordinates"][1], g["coordinates"][0]))
        if p.get("natural") == "coastline":
            if g["type"] == "LineString":
                kiyi[i] = g["coordinates"]
            elif i not in kiyi and g["type"] == "MultiPolygon":
                kiyi[i] = g["coordinates"][0][0]
        e = etiketler(p)
        if not e or i in yerler:
            continue
        # Ortası: çevreleyen dikdörtgenin merkezi (Overpass "center" ile aynı).
        x0 = y0 = 999.0
        x1 = y1 = -999.0
        for x, y in noktalar(g):
            x0, x1, y0, y1 = min(x0, x), max(x1, x), min(y0, y), max(y1, y)
        yerler[i] = (e, (p.get("name") or "").strip()[:90], round((y0 + y1) / 2, 5), round((x0 + x1) / 2, 5))
    os.remove(ara)
    os.remove(satir)

    ov = None
    if overture:
        import overture_birlestir
        ov, ham = overture_birlestir.oku(overture)
        ek, ozet = overture_birlestir.birlestir(list(yerler.values()), ham, yerlesim)
        print("Overture", ov, len(ham), "yer;", dict(ozet), flush=True)
        for n, y in enumerate(ek):
            yerler[f"o{n}"] = tuple(y)
    fsq = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fsq-tr.json.gz")
    if overture and os.path.exists(fsq):
        import fsq_birlestir
        ek, ozet = fsq_birlestir.birlestir(list(yerler.values()), fsq_birlestir.ac(fsq), yerlesim)
        print("Foursquare", len(ek), dict(ozet), flush=True)
        for n, y in enumerate(ek):
            yerler[f"f{n}"] = tuple(y)

    sayi = collections.Counter(t for e, *_ in yerler.values() for t in e)
    print(len(yerler), "yer,", len(kiyi), "kıyı parçası", sayi.most_common(40), flush=True)
    eksik = {k: sayi[k] for k, v in en_az.items() if sayi[k] < v}
    if eksik or (en_az and len(kiyi) < 100):
        raise SystemExit(f"beklenenden az veri, yayımlanmadı: {eksik} kıyı {len(kiyi)}")

    kk = collections.defaultdict(list)
    for c in kiyi.values():
        # 25 m'den sık noktalar seyreltilir; uçlar korunur.
        s = [c[0]]
        for q in c[1:-1]:
            if metre(s[-1][1], s[-1][0], q[1], q[0]) >= 25:
                s.append(q)
        s.append(c[-1])
        acik = {}
        for n, (lo, la) in enumerate(s):
            pay = KIYI
            # Uzun düz parçada kare iki uç arasında kalabilir: komşuya uzaklık kadar pay eklenir.
            for m in (n - 1, n + 1):
                if 0 <= m < len(s):
                    pay = max(pay, KIYI + metre(la, lo, s[m][1], s[m][0]))
            for k in kareler(la, lo, pay):
                son = acik.get(k)
                if son and son[0] == n - 1:
                    son[1].extend((round(la * 1e5), round(lo * 1e5)))
                    son[0] = n
                else:
                    cizgi = [round(la * 1e5), round(lo * 1e5)]
                    kk[k].append(cizgi)
                    acik[k] = [n, cizgi]

    tarih = subprocess.run(["osmium", "fileinfo", "-g", "header.option.osmosis_replication_timestamp", girdi],
                           capture_output=True, text=True).stdout.strip()
    yaz(cikti, yerler, kk, tarih, ov, sayi)


if __name__ == "__main__":
    TR = {"amenity=school": 10000, "amenity=pharmacy": 4000, "amenity=hospital": 700, "shop=supermarket": 5000,
          "highway=bus_stop": 10000}
    main(sys.argv[1], sys.argv[2], {} if sys.argv[-1] == "dene" else TR,
         next((a for a in sys.argv[3:] if a != "dene"), None))
