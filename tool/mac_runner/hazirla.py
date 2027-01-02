# flutter create'in ürettiği macos/ klasörünü Compass Pro'ya çevirir (derleme makinesinde çalışır).
import pathlib
import plistlib
import re
import shutil

AD = 'Compass Pro by Raina Kara'
# KİLİTLİ: kayıtların klasörü (~/Library/Application Support/<kimlik>) bu addan gelir, değişirse program verileri bulamaz.
KIMLIK = 'com.rainakara.compasspro'
R = pathlib.Path('macos/Runner')
K = pathlib.Path('tool/mac_runner')
for f in ('MainFlutterWindow.swift', 'AppDelegate.swift'):
    shutil.copy(K / f, R / f)

x = R / 'Configs/AppInfo.xcconfig'
s = x.read_text()
s = re.sub(r'PRODUCT_NAME = .*', f'PRODUCT_NAME = {AD}', s)
s = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = .*', f'PRODUCT_BUNDLE_IDENTIFIER = {KIMLIK}', s)
s = re.sub(r'PRODUCT_COPYRIGHT = .*', 'PRODUCT_COPYRIGHT = Raina Kara', s)
x.write_text(s)
assert AD in s and KIMLIK in s

p = pathlib.Path('macos/Runner.xcodeproj/project.pbxproj')
s = p.read_text()
s = re.sub(r'MACOSX_DEPLOYMENT_TARGET = [\d.]+;', 'MACOSX_DEPLOYMENT_TARGET = 14.0;', s)
s = s.replace('emlak_asistan.app', f'{AD}.app').replace(f'path = {AD}.app', f'path = "{AD}.app"')
p.write_text(s)
pod = pathlib.Path('macos/Podfile')
if pod.exists():
    pod.write_text(re.sub(r"platform :osx, '[\d.]+'", "platform :osx, '14.0'", pod.read_text()))

# App Store dışı dağıtım: korumalı alan (sandbox) yok, ofis ağı ve yedek klasörleri serbest.
for f in ('Release.entitlements', 'DebugProfile.entitlements'):
    with open(R / f, 'wb') as d:
        plistlib.dump({
            'com.apple.security.app-sandbox': False,
            'com.apple.security.cs.allow-jit': True,
            'com.apple.security.network.client': True,
            'com.apple.security.network.server': True,
            'com.apple.security.files.user-selected.read-write': True,
            'com.apple.security.files.downloads.read-write': True,
        }, d)

i = R / 'Info.plist'
b = plistlib.loads(i.read_bytes())
b.update({
    'CFBundleDisplayName': AD,
    'CFBundleDevelopmentRegion': 'tr',
    'LSApplicationCategoryType': 'public.app-category.business',
    'NSLocalNetworkUsageDescription': 'Compass Pro, ofisteki diğer bilgisayarları ve telefonunuzu aynı ağda bulup eşitlemek için bu izni kullanır.',
    'NSDocumentsFolderUsageDescription': 'Compass Pro yedeklerinizi ve indirdiğiniz belgeleri Belgeler klasöründeki Compass Pro klasörüne kaydeder.',
    'NSDesktopFolderUsageDescription': 'Compass Pro istediğiniz dosyayı masaüstüne kaydeder.',
    'NSDownloadsFolderUsageDescription': 'Compass Pro seçtiğiniz dosyayı İndirilenler klasöründen okur.',
    'NSRemovableVolumesUsageDescription': 'Compass Pro USB diskteki yedeğinizi bulmak ve oraya yedek almak için bu izni kullanır.',
    'NSNetworkVolumesUsageDescription': 'Compass Pro ağdaki diske yedek almak için bu izni kullanır.',
    'NSPhotoLibraryAddUsageDescription': 'Compass Pro seçtiğiniz mülk fotoğraflarını Fotoğraflar uygulamasına kaydeder.',
    'NSAppTransportSecurity': {'NSAllowsArbitraryLoadsInWebContent': True},
})
i.write_bytes(plistlib.dumps(b))
print('mac klasoru hazir:', AD)
