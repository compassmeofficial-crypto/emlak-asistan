"""Logo 5'ten (tool/logo/logo5-kaynak.jpg) uygulama varlıklarını üretir.

Arka plan düşük dereceli bir polinomla modellenir; farktan şeffaf emblem ve yazı katmanları çıkarılır.
Çıktılar: assets/logo/{amblem,yazi}.png, assets/logo/zemin.png (64x64 arka plan),
android_ikon/res/**, docs/play-store/ikon-512.png.
Çalıştırma: python3 tool/logo/logo5_hazirla.py
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

KOK = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(KOK, 'tool', 'logo', 'logo5-kaynak.jpg')
im = Image.open(SRC).convert('RGB')
H, W = im.height, im.width
a = np.asarray(im).astype(np.float64)
mx = a.max(axis=2)

# --- arka plan modeli (polinom, dayanıklı) ---
yy, xx = np.mgrid[0:H, 0:W]
u = xx / (W - 1) * 2 - 1
v = yy / (H - 1) * 2 - 1
def feats(u, v, d):
    return np.stack([u**i * v**j for i in range(d + 1) for j in range(d + 1 - i)], axis=-1)
D = 4
F = feats(u, v, D)
logo = mx > 120
from scipy.ndimage import binary_dilation
logo = binary_dilation(logo, iterations=45)
ok = ~logo
sub = np.zeros_like(ok); sub[::3, ::3] = True
sel = ok & sub
bg = np.zeros_like(a)
for c in range(3):
    m = sel.copy()
    for _ in range(4):
        coef, *_ = np.linalg.lstsq(F[m], a[..., c][m], rcond=None)
        res = F @ coef - a[..., c]
        m = sel & (np.abs(res) < 6)
    bg[..., c] = np.clip(F @ coef, 0, 255)
    print('kanal', c, 'artik RMS', float(np.sqrt(np.mean(res[sel] ** 2))))

# --- alfa (fark eşlemesi) ---
diff = a - bg
dmax = np.abs(diff).max(axis=2)
lo, hi = 10.0, 50.0
al = np.clip((dmax - lo) / (hi - lo), 0, 1)
al = al * al * (3 - 2 * al)
# Arka plandaki ışık huzmesi gibi şeyler sızmasın: alfa, parlak logo çekirdeğine yakınlıkla sınırlı.
from scipy.ndimage import distance_transform_edt
al_s = np.maximum(al, 1e-3)[..., None]
fg = np.clip(np.where(al[..., None] > 0.999, a, bg + diff / al_s), 0, 255)
CX = 627
# Bölgeler: emblem = üst kısım + güney ibresinin ucu (yazının satırlarına birkaç piksel girer).
y_idx = np.arange(H)[:, None]
x_idx = np.arange(W)[None, :]
E_BOL = (y_idx < 832) | ((np.abs(x_idx - 628) <= 16) & (y_idx < 843))
cekirdek = mx > 140
c_e = cekirdek & E_BOL
c_t = cekirdek & ~E_BOL & (y_idx >= 832)
def yakin(c):
    return np.clip(1 - distance_transform_edt(~c) / 34.0, 0, 1) ** 1.5
al_e = al * yakin(c_e) * E_BOL
al_t = al * yakin(c_t) * (~E_BOL) * (y_idx >= 832)
def katman(alfa):
    return Image.fromarray(np.dstack([fg, alfa * 255]).astype(np.uint8), 'RGBA')
LE, LT = katman(al_e), katman(al_t)

# ortak kırpma kutusu (iki katman aynı boyutta ve hizalı)
ae = np.asarray(LE)[..., 3]; at = np.asarray(LT)[..., 3]
ys_e, xs_e = np.where(ae > 40); ys_t, xs_t = np.where(at > 40)
y0 = max(0, ys_e.min() - 12); y1 = ys_t.max() + 14
yarim = int(max(CX - xs_e.min(), xs_e.max() - CX, CX - xs_t.min(), xs_t.max() - CX) + 14)
kutu = (CX - yarim, y0, CX + yarim, y1)
emb_tam = LE.crop(kutu); yaz_tam = LT.crop(kutu)
# emblem simgesi için sıkı kırpma (ikonlar)
ey1 = ys_e.max() + 12
emb = LE.crop((CX - int(max(CX - xs_e.min(), xs_e.max() - CX) + 14), y0, CX + int(max(CX - xs_e.min(), xs_e.max() - CX) + 14), ey1))
print('katman', emb_tam.size, 'emblem simgesi', emb.size)

os.makedirs(os.path.join(KOK, 'assets', 'logo'), exist_ok=True)
emb_tam.save(os.path.join(KOK, 'assets', 'logo', 'amblem.png'))
yaz_tam.save(os.path.join(KOK, 'assets', 'logo', 'yazi.png'))
zemin = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8)).resize((64, 64), Image.LANCZOS)
zemin.save(os.path.join(KOK, 'assets', 'logo', 'zemin.png'))

# --- ikonlar ---
bg_img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
merkez = tuple(int(x) for x in bg[H // 2, W // 2])
print('merkez zemin rengi', '#%02X%02X%02X' % merkez)

# İkon zemini: merkezden aydınlık, kenarda koyu lacivert (koyu duvar kağıdında da seçilsin).
GRAD = [(0.0, (0x03, 0x10, 0x2B)), (0.5, (0x1B, 0x4F, 0x96)), (1.0, (0x2E, 0x78, 0xD0))]
def gradyan_zemin(boyut):
    yy, xx = np.mgrid[0:boyut, 0:boyut]
    d = np.sqrt((xx / boyut - 0.5) ** 2 + (yy / boyut - 0.46) ** 2) / 0.75
    d = np.clip(d, 0, 1)
    out = np.zeros((boyut, boyut, 3))
    for (p0, c0), (p1, c1) in zip(GRAD, GRAD[1:]):
        m = (d >= p0) & (d <= p1)
        t = ((d - p0) / (p1 - p0))[m][:, None]
        out[m] = np.array(c0) * (1 - t) + np.array(c1) * t
    return Image.fromarray(out.astype(np.uint8))

def halka_merkezi(im):
    a = np.asarray(im)[..., 3] > 40
    gen = np.array([(np.where(r)[0].max() - np.where(r)[0].min()) if r.any() else 0 for r in a])
    y = int(np.argmax(gen))
    xs_ = np.where(a[y])[0]
    return (xs_.min() + xs_.max()) / 2.0, float(y)

HX, HY = halka_merkezi(emb)
print('halka merkezi (emblem içinde)', HX, HY, 'emblem', emb.size)

# --- ikona özel varyant: N harfi yok, altın daha parlak, halka daha kalın ---
from PIL import ImageEnhance
def ikon_varyanti(e):
    a = np.array(e)
    al = a[..., 3]
    x0, x1 = int(HX) - 35, int(HX) + 35
    band = al[:, x0:x1].max(axis=1)
    y = int(np.where(band > 200)[0][0])
    while y < len(band) and band[y] > 200:
        y += 1                      # N harfinin bittiği yer
    a[: y + 2, int(HX) - 60:int(HX) + 60, 3] = 0   # N harfini sil
    al = a[..., 3]
    y_uc = int(np.where(al[:, x0:x1].max(axis=1) > 200)[0][0])  # kuzey ibresinin ucu
    # altını parlat ve doygunlaştır
    rgb = Image.fromarray(a[..., :3])
    rgb = ImageEnhance.Color(rgb).enhance(1.30)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.12)
    rgb = ImageEnhance.Brightness(rgb).enhance(1.07)
    a[..., :3] = np.array(rgb)
    # halka bandını kalınlaştır (premultiplied max filtresi)
    h, w = al.shape
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot(xx - HX, yy - HY)
    RR = 260.0
    bant = np.clip(1 - (np.abs(r - RR) - 26) / 8, 0, 1)
    af = a[..., 3].astype(float) / 255
    pre = [Image.fromarray((a[..., c] * af).astype(np.uint8)).filter(ImageFilter.MaxFilter(9)) for c in range(3)]
    ad = Image.fromarray(a[..., 3]).filter(ImageFilter.MaxFilter(9))
    pre = np.stack([np.array(c, dtype=float) for c in pre], -1)
    adf = np.array(ad, dtype=float)
    unp = np.clip(pre / np.maximum(adf[..., None] / 255, 1e-3), 0, 255)
    yeni = np.dstack([unp, adf])
    a = (a * (1 - bant[..., None]) + yeni * bant[..., None]).astype(np.uint8)
    return Image.fromarray(a, 'RGBA'), HY - y_uc

emb_ikon, UST_MESAFE = ikon_varyanti(emb)
print('ikon varyantı: kuzey ucu mesafesi', UST_MESAFE)

# Ana ekran kartı için: halka merkezi tuvalin tam ortasında olacak şekilde dolgulu emblem.
_W2 = 2 * int(np.ceil(max(HX, emb_ikon.width - HX)))
_H2 = 2 * int(np.ceil(max(HY, emb_ikon.height - HY)))
_kart = Image.new('RGBA', (_W2, _H2), (0, 0, 0, 0))
_kart.paste(emb_ikon, (int(round(_W2 / 2 - HX)), int(round(_H2 / 2 - HY))), emb_ikon)
# Mavi ışık huzmesi / mavi kalıntılar: altın olmayan (mavi baskın) pikseller şeffaflaşır.
_a = np.array(_kart).astype(np.float32)
_fark = _a[..., 2] - _a[..., 0]
_a[..., 3] *= np.clip(1 - (_fark - 8) / 30, 0, 1)
_kart = Image.fromarray(_a.clip(0, 255).astype(np.uint8), 'RGBA')
_kart = _kart.resize((480, int(round(480 * _H2 / _W2))), Image.LANCZOS)
_kart.save(os.path.join(KOK, 'assets', 'logo', 'amblem_ikon.png'))
print('kart emblemi', _kart.size, 'halka yarıçapı/genişlik', round(260 / _W2, 3))

def yerlestir(tuval, boyut, ust_oran):
    """Halka merkezini tuvalin merkezine koyar; N ucu merkezden boyut*ust_oran uzakta olur."""
    k = ust_oran * boyut / UST_MESAFE
    e = emb_ikon.resize((max(1, int(emb_ikon.width * k)), max(1, int(emb_ikon.height * k))), Image.LANCZOS)
    r, g, b, al = e.split()
    keskin = Image.merge('RGB', (r, g, b)).filter(ImageFilter.UnsharpMask(radius=1.4, percent=70, threshold=2))
    e = Image.merge('RGBA', (*keskin.split(), al))
    tuval.paste(e, (int(round(boyut / 2 - HX * k)), int(round(boyut / 2 - HY * k))), e)

def emblem_kare(boyut, ust_oran):
    tuval = gradyan_zemin(boyut)
    yerlestir(tuval, boyut, ust_oran)
    return tuval

def ciz(yol, im):
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    im.save(yol)

res = os.path.join(KOK, 'android_ikon', 'res')
# Play 512
ciz(os.path.join(KOK, 'docs', 'play-store', 'ikon-512.png'), emblem_kare(512, 0.44).convert('RGB'))
# Klasik (yuvarlak köşeli kare) ve uyarlanabilir ön plan
yog = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for k, px in yog.items():
    s = 4
    kare = emblem_kare(px * s, 0.44).convert('RGBA')
    maske = Image.new('L', kare.size, 0)
    ImageDraw.Draw(maske).rounded_rectangle([0, 0, kare.width - 1, kare.height - 1], radius=int(kare.width * 0.22), fill=255)
    kare.putalpha(maske)
    ciz(os.path.join(res, 'mipmap-' + k, 'ic_launcher.png'), kare.resize((px, px), Image.LANCZOS))
fg = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
for k, px in fg.items():
    tuval = Image.new('RGBA', (px, px), (0, 0, 0, 0))
    yerlestir(tuval, px, 30 / 108)  # kuzey ucu merkezden 30dp; W/E uçları ~32dp: 66dp güvenli dairenin içinde
    ciz(os.path.join(res, 'mipmap-' + k, 'ic_launcher_foreground.png'), tuval)
renk = '#%02X%02X%02X' % GRAD[1][1]
os.makedirs(os.path.join(res, 'drawable'), exist_ok=True)
open(os.path.join(res, 'drawable', 'ic_launcher_bg.xml'), 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient
        android:type="radial"
        android:centerX="0.5"
        android:centerY="0.46"
        android:gradientRadius="75%p"
        android:startColor="#03102B"
        android:centerColor="#1B4F96"
        android:endColor="#2E78D0" />
</shape>
''')
xml = os.path.join(res, 'values', 'ic_launcher_background.xml')
open(xml, 'w').write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">%s</color>\n</resources>\n' % renk)
print('tamam')

# Kaynak logoda yazım hatası var (COMPAS): yazı katmanını COMPASS olarak düzelt.
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'yazi_duzelt.py')).read())
duzelt(os.path.join(KOK, 'assets', 'logo', 'yazi.png'))
print('yazı katmanı COMPASS PRO olarak düzeltildi')

# Açılış emblemindeki mavi ışık huzmesini temizle.
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mavi_temizle.py')).read())
temizle(os.path.join(KOK, 'assets', 'logo', 'amblem.png'))
print('amblem: mavi huzme temizlendi')
