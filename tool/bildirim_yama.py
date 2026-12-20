"""flutter create ile uretilen android klasorune bildirim ayarlarini ekler."""
import glob
import re

man = 'android/app/src/main/AndroidManifest.xml'
s = open(man, encoding='utf-8').read()
# SCHEDULE_EXACT_ALARM: randevu hatirlatmasi dakikasinda gelsin (kullanici izin verirse).
for izin in ['POST_NOTIFICATIONS', 'RECEIVE_BOOT_COMPLETED', 'VIBRATE', 'SCHEDULE_EXACT_ALARM']:
    if izin not in s:
        s = s.replace('<application', f'<uses-permission android:name="android.permission.{izin}"/>\n    <application', 1)
# Zamanlanmis bildirimleri tetikleyen alicilar (eklenti bunlari kendisi eklemez; yoksa bildirim hic calmaz).
if 'ScheduledNotificationReceiver' not in s:
    alicilar = '''
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>'''
    assert s.count('</application>') == 1
    s = s.replace('</application>', alicilar.lstrip('\n'), 1)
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
