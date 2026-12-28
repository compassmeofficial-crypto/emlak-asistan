# Yollar, demiryolları ve arazi kullanımı: Geofabrik GeoPackage dosyasından (OpenStreetMap, ODbL 1.0).
#   python3 tool/cevre_veri.py turkey.gpkg cikti/tr      (shapely gerekir)
# Çıktı: k/<satır>/<sütun>.json   harita verisiyle aynı 0,05 derecelik kareler; her karede 1,1 km pay vardır.
#   {"anayol": [[ref, enlem, boylam, ...], ...], "sanayi": [[...]], ...}
#   Çizgi türleri (CIZGI) açık çizgidir; ötekiler kapalı halkadır (nokta içindeyse uzaklık 0). Sayılar 1e-5 derece.
#   Kareyi tümüyle kaplayan alan 5 köşeli kutu olarak durur. "mahalle": halkanın başında adı yazar, payı yoktur.
# Askeri alanlar bilerek alınmaz.
import collections, json, math, os, sqlite3, sys

import shapely
from shapely import clip_by_rect, from_wkb

ADIM, PAY = 20, 1100
CIZGI = {"anayol", "demiryolu"}
KAYNAK = [  # (tür, katman, fclass listesi, en az alan m2)
    ("anayol", "gis_osm_roads_free", ("motorway", "trunk", "primary"), 0),
    ("demiryolu", "gis_osm_railways_free", ("rail",), 0),
    ("sanayi", "gis_osm_landuse_a_free", ("industrial",), 3000),
    ("ocak", "gis_osm_landuse_a_free", ("quarry",), 3000),
    ("copluk", "gis_osm_landuse_a_free", ("landfill",), 1000),
    ("mezarlik", "gis_osm_landuse_a_free", ("cemetery",), 300),
    ("orman", "gis_osm_landuse_a_free", ("forest",), 10000),
    ("bahce", "gis_osm_landuse_a_free", ("orchard", "vineyard"), 2000),
    ("su", "gis_osm_water_a_free", ("water", "reservoir", "riverbank"), 10000),
    ("koruma", "gis_osm_protected_areas_a_free", None, 0),
    ("mahalle", "gis_osm_adminareas_a_free", ("admin_level8", "admin_level9", "admin_level10"), 0),
]


def wkb(b):
    return from_wkb(b[8 + (0, 32, 48, 48, 64)[(b[3] >> 1) & 7]:])


def parcalar(g, cizgi):
    for p in getattr(g, "geoms", [g]):
        if p.is_empty:
            continue
        if cizgi:
            if p.geom_type == "LineString":
                yield p.coords
        elif p.geom_type == "Polygon":
            yield p.exterior.coords
        elif hasattr(p, "geoms"):
            yield from parcalar(p, cizgi)


def main(girdi, cikti, kareler=None):
    c = sqlite3.connect(f"file:{girdi}?mode=ro", uri=True)
    kare = collections.defaultdict(lambda: collections.defaultdict(list))
    for tur, katman, sinif, alan in KAYNAK:
        cizgi = tur in CIZGI
        kolon = "ref, tunnel" if tur == "anayol" else "name, tunnel" if cizgi else "NULL, NULL" if tur == "koruma" else "name, NULL"
        q = f'SELECT geom, {kolon} FROM "{katman}"'
        if sinif:
            q += " WHERE fclass IN (%s)" % ",".join(f"'{x}'" for x in sinif)
        n = 0
        for b, ad, tunel in c.execute(q):
            if tunel == "T":
                continue
            g = wkb(b)
            x0, y0, x1, y1 = g.bounds
            olcek = 110574 * 111320 * math.cos(math.radians(y0))
            if alan and g.area * olcek < alan:
                continue
            g = shapely.simplify(g, 0.00005 if tur != "orman" else 0.0001)
            if not cizgi:
                g = shapely.make_valid(g)
            n += 1
            de = 0 if tur == "mahalle" else PAY / 110574
            db = de and PAY / (111320 * math.cos(math.radians(y1)))
            for y in range(math.floor((y0 - de) * ADIM), math.floor((y1 + de) * ADIM) + 1):
                for x in range(math.floor((x0 - db) * ADIM), math.floor((x1 + db) * ADIM) + 1):
                    if kareler and (y, x) not in kareler:
                        continue
                    k = clip_by_rect(g, x / ADIM - db, y / ADIM - de, (x + 1) / ADIM + db, (y + 1) / ADIM + de)
                    if k.is_empty:
                        continue
                    for p in parcalar(k, cizgi):
                        d = []
                        for lo, la in p:
                            q2 = (round(la * 1e5), round(lo * 1e5))
                            if d[-2:] != [*q2]:
                                d += q2
                        if len(d) >= (4 if cizgi else 8):
                            kare[y, x][tur].append(([ad or ""] if tur in ("anayol", "mahalle") else []) + d)
        print(tur, n, flush=True)
    boy = 0
    enb = (0, None)
    for (y, x), v in kare.items():
        os.makedirs(f"{cikti}/k/{y}", exist_ok=True)
        m = json.dumps(v, ensure_ascii=False, separators=(",", ":")).encode()
        open(f"{cikti}/k/{y}/{x}.json", "wb").write(m)
        boy += len(m)
        enb = max(enb, (len(m), (y, x)))
    json.dump({"kaynak": "© OpenStreetMap contributors (ODbL 1.0), Geofabrik", "kare": len(kare)}, open(f"{cikti}/bilgi.json", "w"), ensure_ascii=False)
    print("kare", len(kare), "MB", round(boy / 1e6, 1), "en büyük", enb)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
