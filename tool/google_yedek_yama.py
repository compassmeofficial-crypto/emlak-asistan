"""flutter create ile uretilen android klasorune Google yedegi ajanini ekler (yalnizca kayitlar yedeklenir)."""
import pathlib
import re
import shutil

man = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = man.read_text(encoding='utf-8')
if 'YedekAjani' not in s:
    assert 'android:allowBackup' not in s and s.count('<application') == 1
    s = re.sub(r'<application', '<application\n        android:allowBackup="true"\n        android:fullBackupOnly="true"\n'
               '        android:backupAgent="com.rainakara.compasspro.YedekAjani"', s, count=1)
    man.write_text(s, encoding='utf-8')
hedef = pathlib.Path('android/app/src/main/java/com/rainakara/compasspro')
hedef.mkdir(parents=True, exist_ok=True)
shutil.copy('tool/android/YedekAjani.java', hedef)
print('Google yedegi ajani eklendi')
