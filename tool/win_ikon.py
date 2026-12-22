# Windows uygulama simgesi: logodan çok boyutlu .ico üretir (yalnızca Windows derlemesinde çalışır).
from PIL import Image
im = Image.open('assets/logo/amblem_ikon.png').convert('RGBA')
w, h = im.size
k = max(w, h)
kare = Image.new('RGBA', (k, k), (0, 0, 0, 0))
kare.paste(im, ((k - w) // 2, (k - h) // 2))
kare.save('windows/runner/resources/app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print('ikon hazir')
