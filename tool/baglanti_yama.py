"""flutter create ile uretilen android klasorune kameradan eslesme baglantisini ekler (tekrar calistirilabilir)."""
import pathlib
import re
import shutil

man = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = man.read_text(encoding='utf-8')
if 'EslestirActivity' not in s:
    assert s.count('</application>') == 1
    s = s.replace('</application>', '''    <activity
            android:name="com.rainakara.compasspro.EslestirActivity"
            android:exported="true"
            android:excludeFromRecents="true"
            android:noHistory="true"
            android:taskAffinity=""
            android:theme="@android:style/Theme.NoDisplay">
            <!-- https adresi: site bu uygulamayi tanidigi icin (assetlinks.json) sorulmadan acilir. -->
            <intent-filter android:autoVerify="true">
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="https" android:host="compasspro.com.tr" android:path="/eslestir"/>
            </intent-filter>
            <!-- Eski bilgisayar surumlerinin karekodu. -->
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="compasspro" android:host="eslestir"/>
            </intent-filter>
        </activity>
    </application>''')
    man.write_text(s, encoding='utf-8')

hedef = pathlib.Path('android/app/src/main/java/com/rainakara/compasspro')
hedef.mkdir(parents=True, exist_ok=True)
shutil.copy('tool/android/EslestirActivity.java', hedef)

ana = list(pathlib.Path('android/app/src/main/kotlin').rglob('MainActivity.kt'))
assert len(ana) == 1, ana
k = ana[0].read_text(encoding='utf-8')
if 'compass/baglanti' not in k:
    k, n = re.subn(r'class MainActivity\s*:\s*FlutterActivity\(\)\s*$', '''class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "compass/baglanti")
            .setMethodCallHandler { c, r ->
                if (c.method == "al") r.success(com.rainakara.compasspro.EslestirActivity.al()) else r.notImplemented()
            }
    }
}
''', k)
    assert n == 1, 'MainActivity beklenen bicimde degil:\n' + k
    ana[0].write_text(k, encoding='utf-8')
print('Kameradan eslesme eklendi')
