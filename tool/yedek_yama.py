"""Android otomatik yedegini (kullanicinin kendi Google hesabi) ayarlar. Izin gerektirmez.
Kayitlar, ayarlar ve veritabani uygulama silinip yeniden kurulunca (Play'den) geri gelir.
Foto/video klasoru (app_flutter/mulk_foto) Google'in 25 MB sinirini asmasin diye bulut yedeginden cikarilir;
cihazdan cihaza aktarimda (device-transfer) yine dahildir. Medya icin uygulamadaki Yedek al zip'i kullanilir."""
import os
import re

xml = 'android/app/src/main/res/xml'
os.makedirs(xml, exist_ok=True)
open(f'{xml}/backup_rules.xml', 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="utf-8"?>\n<full-backup-content>\n'
    '    <exclude domain="root" path="app_flutter/mulk_foto"/>\n</full-backup-content>\n')
open(f'{xml}/data_extraction_rules.xml', 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="utf-8"?>\n<data-extraction-rules>\n    <cloud-backup>\n'
    '        <exclude domain="root" path="app_flutter/mulk_foto"/>\n    </cloud-backup>\n'
    '    <device-transfer>\n        <include domain="root" path="."/>\n    </device-transfer>\n</data-extraction-rules>\n')

man = 'android/app/src/main/AndroidManifest.xml'
s = open(man, encoding='utf-8').read()
if 'dataExtractionRules' not in s:
    s = re.sub(r'allowBackup="[^"]*"\s*', '', s)
    s, n = re.subn(r'<application', '<application\n        android:allowBackup="true"\n'
                   '        android:fullBackupContent="@xml/backup_rules"\n'
                   '        android:dataExtractionRules="@xml/data_extraction_rules"', s, count=1)
    assert n == 1
    open(man, 'w', encoding='utf-8').write(s)
    print('otomatik yedek ayarlandi')
