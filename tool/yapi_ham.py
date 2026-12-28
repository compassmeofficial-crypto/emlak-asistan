# Overture Maps yapılarını (ODbL 1.0) 3 saniyelik hücrelerde sayar: python3 tool/yapi_ham.py yapi.parquet
# Alan, yapıyı çevreleyen dikdörtgenin 0,75'i sayılır (yaklaşık).
import re, sys, urllib.request

import duckdb

xml = urllib.request.urlopen("https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/", timeout=60).read().decode()
surum = sorted(re.findall(r"<Prefix>release/(\d{4}-\d\d-\d\d\.\d+)/</Prefix>", xml))[-1]
print("sürüm", surum, flush=True)
c = duckdb.connect()
c.execute("INSTALL httpfs; LOAD httpfs; SET s3_region='us-west-2'; SET preserve_insertion_order=false;")
c.execute(f"""COPY (
  SELECT CAST(floor(la * 1200) AS INT) y, CAST(floor(lo * 1200) AS INT) x, CAST(count(*) AS INT) n, CAST(sum(al) AS FLOAT) a
  FROM (SELECT (bbox.ymin + bbox.ymax) / 2 la, (bbox.xmin + bbox.xmax) / 2 lo,
          0.75 * (bbox.ymax - bbox.ymin) * 110574 * (bbox.xmax - bbox.xmin) * 111320 * cos(radians(bbox.ymin)) al
        FROM read_parquet('s3://overturemaps-us-west-2/release/{surum}/theme=buildings/type=building/*', hive_partitioning=1)
        WHERE bbox.xmin BETWEEN 25.5 AND 45.0 AND bbox.ymin BETWEEN 35.7 AND 42.3)
  GROUP BY ALL) TO '{sys.argv[1]}'""")
print(c.execute(f"SELECT count(*), sum(n), max(n) FROM '{sys.argv[1]}'").fetchall(), flush=True)
