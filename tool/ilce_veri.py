"""Pinlyx/turkiye-il-ilce ilceler.geojson -> assets/data/ilce.json (kucuk, sadelestirilmis).
Kullanim: python3 tool/ilce_veri.py <ilceler.geojson>
Veri: (c) OpenStreetMap contributors, Overture Maps Foundation, ODbL 1.0."""
import json, sys
from shapely.geometry import shape

g = json.load(open(sys.argv[1], encoding='utf-8'))
cikti = []
for f in g['features']:
    geo = shape(f['geometry']).simplify(0.002, preserve_topology=True)
    parcalar = [geo] if geo.geom_type == 'Polygon' else list(geo.geoms)
    halkalar = []
    for p in parcalar:
        r = [round(c * 1000) for xy in p.exterior.coords for c in (xy[1], xy[0])]  # enlem, boylam (x1000)
        if len(r) >= 6:
            halkalar.append(r)
    if halkalar:
        il = f['properties']['il'].replace('â', 'a')  # uygulamadaki il adlariyla ayni (Elazığ, Hakkari)
        cikti.append({'il': il, 'ilce': f['properties']['ilce'], 'p': halkalar})
json.dump({'kaynak': '(c) OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0)',
           'olcek': 1000, 'ilceler': cikti},
          open('assets/data/ilce.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print(len(cikti), 'ilce')
