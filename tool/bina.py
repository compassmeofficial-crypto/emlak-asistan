# 3D binalar: Overture Maps buildings (ODbL 1.0) -> 0,05 derecelik kareler.   python3 tool/bina.py cikti      (duckdb, numpy, shapely)
# Çıktı: b/<satır>/<sütun>.gz   int16 (küçük uçlu), bina başına 7 değer: köşe x, y ve iki kenar vektörü (karenin kenarı 16384),
#   yükseklik: >0 ölçülmüş ya da etiketlenmiş yükseklik (desimetre), <0 kat sayısı (eksili), 0 bilinmiyor.
import collections, gzip, json, os, re, sys, urllib.request

import numpy as np
import shapely

Q, KARE, PARCA = 16384, 0.05, 300000


def dortgen(g):
    """Binayı yerel ölçekte en dar dikdörtgene oturtur: (geçerli mi, satır, sütun, 6 değer)."""
    m = shapely.centroid(g)
    cx, cy = shapely.get_x(m), shapely.get_y(m)
    kk = np.cos(np.radians(cy))
    P, ind = shapely.get_coordinates(g, return_index=True)
    P[:, 0] = (P[:, 0] - cx[ind]) * kk[ind]
    P[:, 1] -= cy[ind]
    d = shapely.oriented_envelope(shapely.multipoints(P, indices=ind))
    ok = shapely.get_type_id(d) == 3
    zarf = shapely.area(d)
    ok &= (zarf < 1.5e-7) | (shapely.area(g) * kk > 0.4 * zarf)  # içi boş büyük şekiller (sur, avlu) alınmaz
    q = shapely.get_coordinates(d[ok]).reshape(-1, 5, 2)[:, :3]
    q[:, :, 0] = q[:, :, 0] / kk[ok, None] + cx[ok, None]
    q[:, :, 1] += cy[ok, None]
    y, x = np.floor(cy[ok] / KARE).astype(int), np.floor(cx[ok] / KARE).astype(int)
    z = np.round((q - np.stack([x, y], 1)[:, None] * KARE) / KARE * Q).astype(np.int32)
    z[:, 2] -= z[:, 1]
    z[:, 1] -= z[:, 0]
    return ok, y, x, np.clip(z.reshape(-1, 6), -32768, 32767)


def main(cikti):
    import duckdb
    xml = urllib.request.urlopen("https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/", timeout=60).read().decode()
    surum = sorted(re.findall(r"<Prefix>release/(\d{4}-\d\d-\d\d\.\d+)/</Prefix>", xml))[-1]
    print("sürüm", surum, flush=True)
    c = duckdb.connect()
    c.execute("INSTALL httpfs; LOAD httpfs; INSTALL spatial; LOAD spatial; SET s3_region='us-west-2'; SET preserve_insertion_order=false; SET memory_limit='9GB';")
    c.execute(f"""COPY (
      SELECT ST_AsWKB(geometry)::BLOB g, CAST(height AS FLOAT) h, CAST(num_floors AS INT) k, coalesce(sources[1].dataset, '') d
      FROM read_parquet('s3://overturemaps-us-west-2/release/{surum}/theme=buildings/type=building/*', hive_partitioning=1)
      WHERE bbox.xmin BETWEEN 25.5 AND 45.0 AND bbox.ymin BETWEEN 35.7 AND 42.3 AND NOT coalesce(is_underground, false)
    ) TO 'bina.parquet' (FORMAT parquet, ROW_GROUP_SIZE 200000)""")
    say = c.execute("SELECT count(*), count(h) FILTER (h > 0), count(k) FILTER (k > 0), count(*) FILTER (h > 0 OR k > 0) FROM 'bina.parquet'").fetchone()
    kay = c.execute("SELECT d, count(*), count(h) FILTER (h > 0), count(k) FILTER (k > 0), median(h) FROM 'bina.parquet' GROUP BY 1 ORDER BY 2 DESC").fetchall()
    print("bina, yükseklikli, katlı, ikisinden biri", say, "\nkaynak", kay, flush=True)
    il = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/data/ilce.json")))
    kareler = set()
    for i in il["ilceler"]:
        for p in i["p"]:
            v = np.array(p, float).reshape(-1, 2) / il["olcek"]
            g = shapely.buffer(shapely.make_valid(shapely.Polygon(v[:, ::-1])), 0.01)
            a, b, d, e = np.floor(np.array(g.bounds) / KARE).astype(int)
            X, Y = np.meshgrid(np.arange(a, d + 1), np.arange(b, e + 1))
            m = shapely.intersects(g, shapely.box(X * KARE, Y * KARE, (X + 1) * KARE, (Y + 1) * KARE))
            kareler |= set(zip(Y[m].tolist(), X[m].tolist()))
    print("Türkiye karesi", len(kareler), flush=True)
    B, n = collections.defaultdict(list), 0
    r = c.execute("SELECT g, h, k FROM 'bina.parquet'")
    while p := r.fetchmany(PARCA):
        g = shapely.from_wkb([bytes(x[0]) for x in p])
        ok, y, x, z = dortgen(g)
        h = np.array([round(min(a[1], 400) * 10) if a[1] and a[1] > 0 else -min(a[2], 90) if a[2] and a[2] > 0 else 0 for a in p])[ok]
        z = np.c_[z, h].astype("<i2")
        s = np.lexsort((x, y))
        for a in np.split(s, np.flatnonzero(np.diff(y[s]) | np.diff(x[s])) + 1):
            t = int(y[a[0]]), int(x[a[0]])
            if t in kareler:
                B[t].append(z[a])
                n += len(a)
    boy = []
    for (y, x), v in B.items():
        b = np.concatenate(v)
        b = b[np.lexsort((b[:, 0], b[:, 1] // 256))]
        os.makedirs(f"{cikti}/b/{y}", exist_ok=True)
        m = gzip.compress(b.tobytes(), 9, mtime=0)
        open(f"{cikti}/b/{y}/{x}.gz", "wb").write(m)
        boy.append(len(m))
    print("yazılan bina", n, "kare", len(boy), "MB", round(sum(boy) / 1e6, 1), "en büyük KB", max(boy) // 1000, flush=True)
    json.dump({"surum": surum, "bina": n, "sayim": say, "kaynak": kay}, open(f"{cikti}/bilgi.json", "w"), ensure_ascii=False)


if __name__ == "__main__":
    main(*sys.argv[1:])
