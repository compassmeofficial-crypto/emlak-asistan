"""Play Store AAB icin release imzasini ortam degiskenlerinden okuyacak sekilde ayarlar.
Gerekli ortam degiskenleri: PLAY_KEYSTORE_PATH, PLAY_KEYSTORE_PASSWORD, PLAY_KEY_ALIAS, PLAY_KEY_PASSWORD."""
import glob
import re

for g in glob.glob('android/app/build.gradle*'):
    t = open(g, encoding='utf-8').read()
    kts = g.endswith('.kts')
    if 'PLAY_KEYSTORE_PATH' in t:
        continue
    if kts:
        blok = '''
    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("PLAY_KEYSTORE_PATH"))
            storePassword = System.getenv("PLAY_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("PLAY_KEY_ALIAS")
            keyPassword = System.getenv("PLAY_KEY_PASSWORD")
        }
    }
'''
        t, n = re.subn(r'\nandroid\s*\{', lambda m: m.group(0) + blok, t, count=1)
        assert n == 1, 'android blogu bulunamadi'
        t, m = re.subn(r'signingConfigs\.getByName\("debug"\)', 'signingConfigs.getByName("release")', t)
    else:
        blok = '''
    signingConfigs {
        release {
            storeFile file(System.getenv("PLAY_KEYSTORE_PATH"))
            storePassword System.getenv("PLAY_KEYSTORE_PASSWORD")
            keyAlias System.getenv("PLAY_KEY_ALIAS")
            keyPassword System.getenv("PLAY_KEY_PASSWORD")
        }
    }
'''
        t, n = re.subn(r'\nandroid\s*\{', lambda m: m.group(0) + blok, t, count=1)
        assert n == 1, 'android blogu bulunamadi'
        t, m = re.subn(r'signingConfigs\.debug', 'signingConfigs.release', t)
    assert m >= 1, 'release imza satiri bulunamadi: ' + g
    open(g, 'w', encoding='utf-8').write(t)
    print('release imzasi ayarlandi:', g)
