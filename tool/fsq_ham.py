# Foursquare OS Places (Apache-2.0) kataloğundan Türkiye'deki açık yerleri indirir. Anahtar FSQ_TOKEN ortam değişkeninden
# okunur, yazdırılmaz. Telefon, e-posta, adres metni ve sosyal hesap alınmaz.
#   python3 tool/fsq_ham.py cikti_klasoru
# Çıktı: fsq-0.parquet, fsq-1.parquet ...: ad, tur (kategori adları), la, lo, yeni (son yenileme), isaret, adr (0 yok, 1 numarasız, 2 numaralı)
import os, sys

import duckdb

KAT = "https://catalog.h3-hub.foursquare.com/iceberg"
T = os.environ["FSQ_TOKEN"].strip()
assert T, "FSQ_TOKEN boş"
c = duckdb.connect()


def yaz(e):
    return str(e).replace(T, "***")[:600]


def duck():
    c.execute("INSTALL httpfs; LOAD httpfs; INSTALL iceberg; LOAD iceberg;")
    c.execute(f"CREATE OR REPLACE SECRET iceberg_secret (TYPE ICEBERG, TOKEN '{T}')")
    c.execute(f"ATTACH 'places' AS places (TYPE iceberg, SECRET iceberg_secret, ENDPOINT '{KAT}')")
    c.execute("CREATE VIEW kaynak AS SELECT * FROM places.datasets.places_os")
    c.execute("SELECT count(*) FROM (SELECT * FROM kaynak LIMIT 1)").fetchall()


def pyice():
    from pyiceberg.catalog import load_catalog
    k = load_catalog("places", **{"type": "rest", "uri": KAT, "warehouse": "places", "token": T,
                                  "header.X-Iceberg-Access-Delegation": "vended-credentials"})
    print("ad alanları", k.list_namespaces(), k.list_tables("datasets"), flush=True)
    t = k.load_table("datasets.places_os")
    ad = {f.name for f in t.schema().fields}
    kol = [x for x in ("name", "latitude", "longitude", "address", "country", "date_refreshed", "date_closed",
                       "fsq_category_labels", "unresolved_flags") if x in ad]
    globals()["tablo"] = t.scan(row_filter="country == 'TR'", selected_fields=tuple(kol)).to_arrow()
    c.register("tablo", globals()["tablo"])
    c.execute("CREATE OR REPLACE VIEW kaynak AS SELECT * FROM tablo")


for yol in (duck, pyice):
    try:
        yol()
        print("bağlandı:", yol.__name__, flush=True)
        break
    except Exception as e:
        print(yol.__name__, "olmadı:", yaz(e), flush=True)
else:
    sys.exit("katalog açılamadı")

try:
    kolon = {r[0]: r[1] for r in c.execute("DESCRIBE SELECT * FROM kaynak").fetchall()}
    print(kolon, flush=True)
    isaret = "array_to_string(unresolved_flags, ',')" if "unresolved_flags" in kolon else "NULL"
    c.execute(f"""CREATE TABLE tr AS SELECT name ad, array_to_string(fsq_category_labels, '|') tur, round(latitude, 5) la, round(longitude, 5) lo,
      CAST(date_refreshed AS VARCHAR) yeni, {isaret} isaret,
      CASE WHEN address IS NULL OR trim(address) = '' THEN 0 WHEN regexp_matches(address, '[0-9]') THEN 2 ELSE 1 END adr
    FROM kaynak WHERE country = 'TR' AND date_closed IS NULL AND name IS NOT NULL
      AND latitude BETWEEN 35.6 AND 42.3 AND longitude BETWEEN 25.5 AND 45""")
    n = c.execute("SELECT count(*) FROM tr").fetchone()[0]
    print("yer", n, "en yeni", c.execute("SELECT max(yeni) FROM tr").fetchone(), flush=True)
    assert n > 100000
    os.makedirs(sys.argv[1], exist_ok=True)
    B = 700000
    c.execute("CREATE TABLE s AS SELECT *, row_number() OVER (ORDER BY tur, la) - 1 r FROM tr")
    for i in range(n // B + 1):
        c.execute(f"COPY (SELECT * EXCLUDE r FROM s WHERE r // {B} = {i} ORDER BY r) TO '{sys.argv[1]}/fsq-{i}.parquet' (FORMAT parquet, COMPRESSION zstd)")
        print(i, os.path.getsize(f"{sys.argv[1]}/fsq-{i}.parquet") // 1000000, "MB", flush=True)
    for r in c.execute("SELECT tur, count(*) FROM tr GROUP BY 1 ORDER BY 2 DESC LIMIT 40").fetchall():
        print(r, flush=True)
except Exception as e:
    sys.exit(yaz(e))
