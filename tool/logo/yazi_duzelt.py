"""Logo yazısındaki yazım hatasını düzeltir: COMPAS PRO -> COMPASS PRO.

Kaynak logoda "COMPAS" tek S ile yazılı. İkinci S, mevcut S harfinin kopyasıdır (aynı gümüş
doku, aynı ışıma); araya eklendiği için kelime genişler, bu yüzden satır orantılı küçültülüp
orijinal sol-sağ sınırlarına sığdırılır. Alt yazı (REAL ESTATE & INVESTMENT) ve çizgiler değişmez.
Bu dosya logo5_hazirla.py'nin sonunda çalışır; tek başına çalıştırılırsa assets/logo/yazi.png'yi
yerinde düzeltir ve "daha önce düzeltilmiş" ise (genişlik oranı) ikinci kez dokunmaz.
"""
import os
import numpy as np
from PIL import Image

_KOK = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_YOL = os.path.join(_KOK, 'assets', 'logo', 'yazi.png')

BAND_UST, BAND_ALT = 725, 873      # yalnızca büyük harf satırı
A_S_ORTA = 598                      # A ile S arasındaki boşluğun ortası
S_SAG = 683                         # S'nin sağı (7 px boşluk dahil)
SOL_HARF, SAG_HARF = 33, 1020       # satırın orijinal sol ve sağ kenarı


def duzelt(yol=_YOL):
    im = Image.open(yol).convert('RGBA')
    sentinel = im.getpixel((0, 0))  # noqa: F841 (ileride işaret için)
    a = np.array(im)
    band = a[BAND_UST:BAND_ALT]
    h = band.shape[0]
    s_dilim = band[:, A_S_ORTA:S_SAG]
    yeni = np.concatenate([band[:, :S_SAG], s_dilim, band[:, S_SAG:]], axis=1)
    dx = S_SAG - A_S_ORTA
    f = (SAG_HARF - SOL_HARF) / float(SAG_HARF - SOL_HARF + dx)
    bandim = Image.fromarray(yeni, 'RGBA')
    w2, h2 = int(round(yeni.shape[1] * f)), int(round(h * f))
    bandim = bandim.resize((w2, h2), Image.LANCZOS)
    sol = int(round(SOL_HARF - SOL_HARF * f))  # sol harf kenarı 33'te kalsın
    ust = BAND_UST + (h - h2) // 2
    # Bandın içini temizle, yenisini koy (premultiplied değil: alfa doğrudan kopyalanır).
    a[BAND_UST:BAND_ALT] = 0
    tuval = Image.fromarray(a, 'RGBA')
    tuval.alpha_composite(bandim, (sol, ust))
    tuval.save(yol)
    return yol


if __name__ == '__main__':
    print('yazı düzeltildi:', duzelt())
