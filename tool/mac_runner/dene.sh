# Kurulum dosyasını Mac'te dener. Her adımın süresi sınırlı: izin sorusu çıkarsa takılıp kalmaz.
AD="Compass Pro by Raina Kara"; V="$HOME/Library/Application Support/com.rainakara.compasspro"
sinir() { perl -e 'alarm shift; exec @ARGV' "$@"; }
mkdir -p ekran; date; uname -m; sw_vers -productVersion
sinir 60 hdiutil attach "$AD.dmg" -nobrowse -mountpoint /tmp/dmg; ls -la /tmp/dmg
sinir 60 ditto "/tmp/dmg/$AD.app" "/Applications/$AD.app"; echo "kopya $?"
sinir 30 hdiutil detach /tmp/dmg -force
defaults write -g AppleLanguages -array tr-TR; defaults write -g AppleLocale -string tr_TR
codesign --verify --deep --strict --verbose=1 "/Applications/$AD.app"
"/Applications/$AD.app/Contents/MacOS/$AD" > ekran/cikti.txt 2>&1 &
for i in 1 2 3 4; do sleep 10; date; sinir 15 screencapture -x ekran/$i.png; echo "ekran $?"; done
tail -30 ekran/cikti.txt
ps aux | grep "[C]ompass Pro by" | cut -c1-150
find "$V" -type f | head; cp "$V"/*.txt "$V"/*.log ekran/ 2>/dev/null
ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i compass && cp ~/Library/Logs/DiagnosticReports/*ompass* ekran/
pgrep -f "$AD.app/Contents/MacOS" >/dev/null || { echo "::error::Program kapandi"; exit 1; }
test -f "$V/veritabani/emlak.db" || { echo "::error::Veritabani olusmadi"; exit 1; }
# Cmd+Q: düzgün kapanmalı
sinir 20 osascript -e "tell application \"$AD\" to quit"; echo "kapat $?"; sleep 4
pgrep -f "$AD.app/Contents/MacOS" && echo "hala acik" || echo "duzgun kapandi"
pkill -f "$AD.app/Contents/MacOS"; exit 0
