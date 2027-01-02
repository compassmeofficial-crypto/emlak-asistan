# Mac simgesi: Apple'ın köşesi yuvarlak karesi, lacivert zemin, altın amblem. Kullanım: python ikon.py <AppIcon.appiconset>
import glob
import os
import re
import sys
from PIL import Image, ImageChops, ImageDraw

B, K, R = 1024, 824, 186
NOKTA = (528, 927, 542, 949)


def ciz(kaynak, oran):
    s = Image.open(kaynak).convert('RGBA')
    if 'kucuk' not in kaynak:  # kaynak çizimde alt ucun yanında kalmış beyaz nokta
        kutu = NOKTA
        s.paste(s.crop((kutu[2] + 4, kutu[1], 2 * kutu[2] + 4 - kutu[0], kutu[3])), kutu[:2])
    zemin = s.getpixel((B // 2, 70))[:3]  # amblemin arkasındaki lacivert
    kat = Image.new('RGBA', (K, K), zemin + (255,))
    n = round(K * oran)
    e = s.resize((n, n), Image.LANCZOS)
    kat.alpha_composite(e.crop(((n - K) // 2,) * 2 + ((n + K) // 2,) * 2) if n > K else e, (0, 0) if n > K else ((K - n) // 2,) * 2)
    m = Image.new('L', (K * 4, K * 4))
    ImageDraw.Draw(m).rounded_rectangle((0, 0, K * 4 - 1, K * 4 - 1), R * 4, fill=255)
    kat.putalpha(ImageChops.multiply(kat.getchannel('A'), m.resize((K, K), Image.LANCZOS)))
    t = Image.new('RGBA', (B, B))
    t.alpha_composite(kat, ((B - K) // 2,) * 2)
    return t


buyuk, kucuk = ciz('tool/logo/win_simge.png', 1.0), ciz('tool/logo/win_simge_kucuk.png', 1.0)
if len(sys.argv) > 1 and sys.argv[1].endswith('.png'):
    buyuk.save(sys.argv[1])
else:
    for f in glob.glob(os.path.join(sys.argv[1], '*.png')):
        n = int(re.findall(r'(\d+)\.png$', f)[0])
        (kucuk if n <= 32 else buyuk).resize((n, n), Image.LANCZOS).save(f)
        print(os.path.basename(f))
