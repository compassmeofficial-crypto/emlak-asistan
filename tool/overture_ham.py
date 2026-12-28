# Overture Maps yer verisinden (CDLA-Permissive-2.0 / Apache-2.0 / CC0) Türkiye'yi indirir.
#   python3 tool/overture_ham.py cikti.ndjson.gz
# Satır: [id, ad, tür (taxonomy.primary), basic_category, güven, durum, enlem, boylam, kaynaklar, adres]
# Telefon, e-posta ve sosyal hesaplar bilerek alınmaz.
import collections, gzip, json, re, sys, urllib.request

import duckdb

KOVA = "https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/"
xml = urllib.request.urlopen(KOVA, timeout=60).read().decode()
surum = sorted(re.findall(r"<Prefix>release/(\d{4}-\d\d-\d\d\.\d+)/</Prefix>", xml))[-1]
print("sürüm", surum, flush=True)
c = duckdb.connect()
c.execute("INSTALL httpfs; LOAD httpfs; SET s3_region='us-west-2'; SET preserve_insertion_order=false;")
kaynak = f"read_parquet('s3://overturemaps-us-west-2/release/{surum}/theme=places/type=place/*', hive_partitioning=1)"
kolon = {r[0] for r in c.execute(f"DESCRIBE SELECT * FROM {kaynak}").fetchall()}
print(sorted(kolon), flush=True)
durum = "operating_status" if "operating_status" in kolon else "NULL"
q = f"""SELECT id, names."primary", taxonomy."primary", basic_category, round(confidence, 3), {durum},
  round((bbox.ymin + bbox.ymax) / 2, 5), round((bbox.xmin + bbox.xmax) / 2, 5),
  list_distinct(list_transform(sources, lambda s: s.dataset)),
  concat_ws(' | ', addresses[1].freeform, addresses[1].locality, addresses[1].postcode)
FROM {kaynak}
WHERE bbox.xmin BETWEEN 25.5 AND 45.0 AND bbox.ymin BETWEEN 35.6 AND 42.3
  AND list_contains(list_transform(addresses, lambda a: a.country), 'TR')"""
tur, kay, dur, n = collections.Counter(), collections.Counter(), collections.Counter(), 0
with gzip.open(sys.argv[1], "wt", encoding="utf-8", compresslevel=9) as f:
    f.write(json.dumps({"surum": surum}) + "\n")
    s = c.execute(q)
    while True:
        p = s.fetchmany(50000)
        if not p:
            break
        for r in p:
            n += 1
            tur[r[2]] += 1
            dur[r[5]] += 1
            kay.update(r[8] or [])
            f.write(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
print(n, "yer", dur, kay, tur.most_common(60), flush=True)
if n < 500000:
    raise SystemExit("beklenenden az yer")
