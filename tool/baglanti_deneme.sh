#!/bin/bash
# Emulatorde: kameranin yaptigi gibi baglantiyi acar; uygulama kapaliyken, arkadayken ve eski karekodla.
P=com.rainakara.compasspro.deneme
B='k2=0123456789abcdef0123456789abcdef&f=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&c=Deneme+PC&a=10.0.2.2&p=47830'
YENI="https://compasspro.com.tr/eslestir#$B"; ESKI="compasspro://eslestir?$B"
mkdir -p ekran
adb install -r emulator.apk
# Gercek uygulamada bunu siteye konan assetlinks.json saglar.
adb shell pm set-app-links --package $P 1 all; adb shell pm set-app-links-user-selection --user cur --package $P true all
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
ac() { adb shell "am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d '$1'"; }
cek() { adb exec-out screencap -p > ekran/$1.png; adb shell dumpsys activity activities | grep -E "topResumedActivity|ResumedActivity" | head -2; }
say() { adb shell dumpsys activity activities | grep -cE "Hist +#[0-9]+: .*MainActivity"; }
echo "== kapaliyken"; ac "$YENI"; sleep 25; cek 1_kapali
echo "== arkadayken"; adb shell input keyevent HOME; sleep 2; ac "$YENI"; sleep 12; cek 2_arkada; echo "MainActivity sayisi: $(say)"
echo "== eski karekod"; adb shell input keyevent HOME; sleep 2; ac "$ESKI"; sleep 12; cek 3_eski; echo "MainActivity sayisi: $(say)"
adb shell run-as $P true 2>/dev/null; adb logcat -d | grep -iE "flutter|AndroidRuntime" | tail -60 > ekran/gunluk.txt
adb shell pidof $P || { echo "::error::uygulama kapandi"; exit 1; }
[ "$(say)" = 1 ] || { echo "::error::uygulama iki kez acildi"; exit 1; }
