#!/bin/bash
# Emulatorde: kameranin yaptigi gibi baglantiyi acar; uygulama kapaliyken, arkadayken ve eski karekodla.
P=com.rainakara.compasspro.deneme
B='k2=0123456789abcdef0123456789abcdef&f=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&c=Deneme+PC&a=10.0.2.2&p=47830'
YENI="https://compasspro.com.tr/eslestir#$B"; ESKI="compasspro://eslestir?$B"
mkdir -p ekran
adb shell settings put global hide_error_dialogs 1 # agir sunucuda sistem ekraninin uyarisi araya girmesin
adb install -r emulator.apk
# Uygulama gokyuzunu saate gore cizer; sanal ekran karti aksam cizimlerinde cokuyor mu diye saat sabitlenir (SAAT=1400).
if [ -n "$SAAT" ]; then adb root; sleep 3; adb wait-for-device; adb shell settings put global auto_time 0; adb shell date "1230${SAAT}2026.00"; fi
sleep 30
# Gercek uygulamada bunu siteye konan assetlinks.json saglar.
adb shell pm set-app-links --package $P 1 all; adb shell pm set-app-links-user-selection --user cur --package $P true all
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
ac() { adb shell "am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d '$1'"; }
cek() { adb exec-out screencap -p > ekran/$1.png; adb shell dumpsys activity activities | grep -E "topResumedActivity|ResumedActivity" | head -2; }
say() { adb shell dumpsys activity activities | grep -cE "Hist +#[0-9]+: .*MainActivity"; }
geri() { adb shell input keyevent BACK; sleep 3; }
metin() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > ekran/$1.xml; }
# Eslestirme sayfasi acildi mi: baslik "Pair" (emulator Ingilizce).
sayfa() { metin $1; cek $1; if grep -qE '(text|content-desc)="[^"]*Pair' ekran/$1.xml; then echo "TAMAM $1"; else echo "::error::$1: eslestirme sayfasi yok"; HATA=1; fi; }
HATA=0
ayakta() { adb get-state >/dev/null 2>&1 || { echo '::error::emulator kapandi (uygulamayla ilgisiz olabilir)'; exit 3; }; }
echo "== ilk kurulum, uygulama kapali: once karsilama, gecince eslestirme sayfasi"
ac "$YENI"; sleep 40; ayakta; cek 0_karsilama
adb shell input tap 997 190; sleep 6; cek 0_gecince; sayfa 1_ilk
geri; cek 1_geri; adb shell input keyevent BACK; sleep 2 # saklama bilgisi simdi cikar, kapatilir
echo "== arkadayken"; adb shell input keyevent HOME; sleep 2; ac "$YENI"; sleep 8; sayfa 2_arkada; echo "MainActivity sayisi: $(say)"
geri
echo "== eski karekod"; adb shell input keyevent HOME; sleep 2; ac "$ESKI"; sleep 8; sayfa 3_eski
geri
echo "== tamamen kapaliyken"; adb shell am force-stop $P; sleep 2; ac "$YENI"; sleep 20; sayfa 4_kapali; echo "MainActivity sayisi: $(say)"
echo "== simgeden acilinca eski baglanti yeniden islenmez"; adb shell am force-stop $P; sleep 2
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 >/dev/null; sleep 20; metin 5_simge; cek 5_simge
grep -qE '(text|content-desc)="[^"]*Pair with' ekran/5_simge.xml && { echo "::error::simgeden acilinca eslestirme acildi"; HATA=1; }
adb shell run-as $P true 2>/dev/null; adb logcat -d | grep -iE "flutter|AndroidRuntime" | tail -60 > ekran/gunluk.txt
adb shell pidof $P || { echo "::error::uygulama kapandi"; exit 1; }
[ "$(say)" = 1 ] || { echo "::error::uygulama iki kez acildi"; exit 1; }
exit $HATA
