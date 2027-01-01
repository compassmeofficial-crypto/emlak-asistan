# Çevresi yüksek binalı yerler -> assets/data/kat.bin.gz (lib/kat_bolgesi.dart okur).   python3 tool/kat_bolgesi.py     (rasterio, numpy, scipy)
# Kaynak: GHS-BUILT-H R2023A (ANBH, 2018), European Commission, Joint Research Centre, CC BY 4.0.
# 0,0025 derecelik hücre, satır 0 güney, hücre başına bir bit (yüksek bit önce): 500 m çevredeki yapılı karelerin ortanca bina boyu 9,5 m ve üstüyse 1.
# Sınama (01.01.2027, kat sayısı elle yazılmış 660 yer): alçak yerin %90'ı doğru gizlenir, 5 katlı yerin %43'ü bulunur. Bu yüzden 0 "yüksek bina yok" demek değildir.
import gzip, os
import numpy as np
import rasterio
from rasterio.windows import from_bounds

U = "/vsicurl/https://jrc-ghsl.s3.eu-central-1.amazonaws.com/ghs-built-h-anbh/r2023a/4326/3asec/2018/GHS_BUILT_H_ANBH_E2018_GLOBE_R2023A_4326_3ss_V1_0.tif"
B0, G0, B1, G1, ADIM, ESIK = 25.5, 35.7, 45.0, 42.3, .0025, 9.5
W, H = round((B1 - B0) / ADIM), round((G1 - G0) / ADIM)

with rasterio.Env(GDAL_DISABLE_READDIR_ON_OPEN="EMPTY_DIR", GDAL_HTTP_MAX_RETRY=6):
    with rasterio.open(U) as d:
        p = from_bounds(B0 - .02, G0 - .02, B1 + .02, G1 + .02, d.transform).round_offsets().round_lengths()
        a, t = d.read(1, window=p), d.window_transform(p)
out = np.zeros((H, W), np.uint8)
yapili = np.add.accumulate(np.add.accumulate((a > 1).astype(np.int32), 0), 1)
for y in range(H):
    e = G0 + (y + .5) * ADIM
    s, dy, dx = int((e - t.f) / t.e), 5, round(500 / (92.6 * np.cos(np.radians(e))))
    c = ((B0 + (np.arange(W) + .5) * ADIM - t.c) / t.a).astype(int)
    say = yapili[s + dy, c + dx] - yapili[s - dy - 1, c + dx] - yapili[s + dy, c - dx - 1] + yapili[s - dy - 1, c - dx - 1]
    for x in np.nonzero(say > 3)[0]:
        z = a[s - dy:s + dy + 1, c[x] - dx:c[x] + dx + 1]
        out[y, x] = np.median(z[z > 1]) >= ESIK
b = gzip.compress(np.packbits(out, axis=1).tobytes(), 9, mtime=0)
open("assets/data/kat.bin.gz", "wb").write(b)
print("hücre", W, H, "yüksek", int(out.sum()), "boyut", len(b))
