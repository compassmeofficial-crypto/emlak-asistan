"""flutter create ile uretilen android klasorune bildirim ayarlarini ekler."""
import glob
import re

man = 'android/app/src/main/AndroidManifest.xml'
s = open(man, encoding='utf-8').read()
for izin in ['POST_NOTIFICATIONS', 'RECEIVE_BOOT_COMPLETED', 'VIBRATE']:
    if izin not in s:
        s = s.replace('<application', f'<uses-permission android:name="android.permission.{izin}"/>\n    <application', 1)
# Telefona otomatik yedek (CompassPro klasoru): Android 11+ icin tum dosyalara erisim, eski surumler icin klasik depolama.
if 'MANAGE_EXTERNAL_STORAGE' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>\n    <application', 1)
open(man, 'w', encoding='utf-8').write(s)

# Eklenti java.time icin core library desugaring ister.
for g in glob.glob('android/app/build.gradle*'):
    t = open(g, encoding='utf-8').read()
    kts = g.endswith('.kts')
    if 'coreLibraryDesugaring' in t:
        continue
    flag = 'isCoreLibraryDesugaringEnabled = true' if kts else 'coreLibraryDesugaringEnabled true'
    t, n = re.subn(r'compileOptions\s*\{', 'compileOptions {\n        ' + flag, t, count=1)
    assert n == 1, 'compileOptions bulunamadi: ' + g
    dep = 'coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if kts else "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'"
    if re.search(r'^dependencies\s*\{', t, re.M):
        t = re.sub(r'^dependencies\s*\{', 'dependencies {\n    ' + dep, t, count=1, flags=re.M)
    else:
        t += '\ndependencies {\n    ' + dep + '\n}\n'
    open(g, 'w', encoding='utf-8').write(t)
    print('desugaring eklendi:', g)
