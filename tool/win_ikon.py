# Windows uygulama ve kurulum simgesi: lacivert yuvarlak zemin üstünde altın amblem (yalnızca Windows derlemesinde çalışır).
# 32 pikselin altında amblem biraz büyük ve parlak olan çizim kullanılır, yoksa küçük boyda kaybolur.
from PIL import Image
import sys

buyuk = Image.open('tool/logo/win_simge.png').convert('RGBA')
kucuk = Image.open('tool/logo/win_simge_kucuk.png').convert('RGBA')
boylar = [16, 20, 24, 32, 40, 48, 64, 128, 256]
kareler = [(kucuk if b <= 32 else buyuk).resize((b, b), Image.LANCZOS) for b in boylar]
yol = sys.argv[1] if len(sys.argv) > 1 else 'windows/runner/resources/app_icon.ico'
kareler[-1].save(yol, sizes=[(b, b) for b in boylar], append_images=kareler[:-1])
print('ikon hazir')
