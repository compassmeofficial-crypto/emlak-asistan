# Emlak Asistan (v1.0 MVP)

Emlak danışmanları için çevrimdışı çalışan CRM, müşteri eşleştirme, hızlı değerleme, sunum PDF'i ve hesaplayıcılar. Flutter (Android öncelikli), yerel SQLite.

Tasarım dokümanı: https://claude.ai/artifact/27FmPmUH2dATe5vnrZrKkX

## Durum (dürüst not)

- Bu kod bir ortamda yazıldı ve **derlenmedi**: orada Dart/Flutter SDK indirilemedi. İlk `flutter analyze` veya `flutter test` birkaç küçük düzeltme isteyebilir (paket sürüm farkları gibi).
- Değerleme, eşleştirme ve hesaplayıcı mantığı Python'da birebir yazılıp senaryolarla doğrulandı; `test/` altındaki Dart testleri bu sayılara dayanır.
- Uygulama arayüzü ve Play Billing hiç çalıştırılmadı; gerçek cihazda denenmelidir.

## Kurulum

1. Flutter SDK kurun (stable). `flutter doctor` temiz olsun.
2. Bu klasörde Android iskeletini üretin (mevcut `lib/`, `test/`, `pubspec.yaml` korunur):
   ```
   flutter create --org com.compasspro --project-name emlak_asistan --platforms android .
   rm -f test/widget_test.dart
   ```
   Flutter varsayılan `test/widget_test.dart` dosyasını ekler; o dosya bu uygulamayı tanımaz ve `flutter test`i bozar, silin.
3. Paketleri alın: `flutter pub get`. Sürüm uyuşmazlığı olursa `flutter pub upgrade --major-versions`.
   `share_plus` ana sürümü değişirse `Share.shareXFiles` çağrıları (`lib/services/pdf_service.dart`, `lib/screens/profile_screen.dart`) yeni API'ye uyarlanmalı.
4. `android/app/src/main/AndroidManifest.xml` içindeki `<manifest>` altına ekleyin (arama, WhatsApp ve PDF paylaşımı için):
   ```xml
   <queries>
     <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="tel"/></intent>
     <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
   </queries>
   <uses-permission android:name="android.permission.INTERNET"/>
   ```
   (`INTERNET` harita karoları içindir. `flutter create` bunu yalnızca debug sürümüne koyar; release için elle ekleyin.)
5. Testler: `flutter test`. Çalıştırma: `flutter run`.

GitHub'a yüklenince `.github/workflows/test.yml` her gönderimde bu adımları (iskelet üretimi, `pub get`, analiz, test) sunucuda çalıştırır; sonuç deponun Actions sekmesinde görünür.

## Tarayıcı demosu

Tasarım incelemesi için uygulama tarayıcıda da derlenebilir (`lib/main_web.dart`, örnek veriyle, veri bellekte tutulur). `web-demo` dalına gönderim `.github/workflows/web.yml` ile derler ve sonucu `web-build` dalına yazar. Telefon uygulaması (`lib/main.dart`) bundan etkilenmez.

## Son eklenenler

- Mülk detayında WhatsApp'a hazır ilan metni (`lib/ilan_metni.dart`). Dahili notlar ve ada/parsel metne girmez.
- `Araçlar → Harita ve çevre analizi` (`lib/cevre.dart`, `lib/screens/map_screen.dart`).
- Arsada oda, kat, bina yaşı alanları gösterilmez (`Mulk.yapili`, `Mulk.olcuMetni`).

## Harita

`Araçlar → Harita ve çevre analizi`: noktaya dokun, 3 km içindeki kapanmış emsalleri (yalnızca koordinatı girilenler) ve aktif portföyü gör. Veri yalnızca danışmanın kendi kayıtlarıdır; bölge piyasa fiyatı, ada/parsel veya imar bilgisi otomatik gelmez. Karolar ücretsiz OpenStreetMap sunucusundan gelir; geliştirme ve küçük kullanım içindir. Yayında yoğun kullanımdan önce OSM karo politikasına uyumu veya ücretsiz katmanı olan bir sağlayıcıyı kontrol edin.

## Google Play

- Play Console'da iki abonelik oluşturun: ürün kimlikleri `pro_monthly` ve `pro_yearly` (`lib/services/billing.dart`).
- Abonelik testi için uygulamayı kapalı test kanalına yükleyip lisans test hesabı kullanın.
- Yayından önce: gizlilik politikası, Veri güvenliği formu, KVKK aydınlatma metni. Kişisel veriler yalnızca cihazda tutulur.
- Satın alma `sunucu/odeme` içindeki sunucuda doğrulanır; adresi ve açık anahtarı `lib/services/odeme_sunucusu.dart` içine yazılana kadar satış kapalıdır.

## Yapı

```
lib/
  valuation.dart    değerleme motoru (emsal düzeltme + ağırlıklı medyan + güven puanı)
  matching.dart     talep-mülk eşleştirme
  emsal_bank.dart   kapanış bankası: otomatik emsal seçimi, koordinat çözümü, Excel/CSV içe aktarma
  calculators.dart  komisyon, kira getirisi, kapora
  models.dart, db.dart, app_state.dart
  services/         pdf_service.dart, billing.dart
  screens/          bugün, portföy, müşteriler, araçlar, profil, paywall
test/               123 birim test: değerleme, eşleştirme, hesaplayıcı, emsal bankası, CSV, koordinat
tools/python_dogrulama/  beklenen değerlerin bağımsız Python hesabı ve günlükleri
assets/fonts/       PDF'te Türkçe karakter için DejaVu Sans
```

## Doğrulama

Dart testlerindeki beklenen değerler `tools/python_dogrulama/` altındaki betiklerle bağımsız olarak hesaplandı (`sh tools/python_dogrulama/calistir.sh`; günlükler `*.log`). Betikler Dart kodunun Python taşımasıdır, kodun kendisini çalıştırmaz. Gerçek doğrulama `flutter test` ile yapılır; bu ortamda Dart SDK'sı indirilemediği için testler henüz çalıştırılmadı.

## Emsal bankası

Mülk "Satıldı" veya "Kiralandı" yapılıp kapanış fiyatı girilince banka dolar. Değerleme ekranında "Bankadan getir" aynı işlem ve türdeki, alanı en çok %35 farklı, son 365 gün içindeki, 3 km içindeki işleri seçer (en çok 10). Koordinat yoksa aynı mahalle 0,5 km, aynı ilçe 2 km sayılır ve emsal "tahmini mesafe" etiketi taşır. Kapanış fiyatı girilmemişse ilan fiyatı kullanılır ve "ilan fiyatı" etiketi görünür. Koordinat, Google Haritalar'dan kopyalanan "41.0082, 28.9784" biçiminde mülk formuna girilir. Excel/CSV yapıştırma, noktalı virgül, sekme veya virgül ayraçlarını tanır; virgül ayraçlıysa ondalık için nokta kullanın.

Veritabanı sürümü 2'ye çıktı (`kapanis_fiyat`, `kapanis_tarih`); mevcut kurulumlar `onUpgrade` ile güncellenir.

## Bilinen eksikler (sonraki iterasyon)

- PDF'te logo yok; yalnızca ofis adı, danışman ve telefon başlığı var.
- Tapu harcı hesabı yok (oranlar mevzuattan doğrulanınca eklenecek).
- Bulut senkron, ekip modu, yapay zeka asistanı, yatırımcı modülü yok.
- Değerleme katsayıları başlangıç varsayımıdır (`ValuationEngine` sabitleri); gerçek kapanış verisiyle kalibre edin.
- Hatırlatıcılar uygulama içindedir; bildirim gönderilmez.
- Pro, sunucunun imzaladığı belgeyle açılır; iptal, iade ve süre bitiminde kapanır (`BillingService`). Gerçek cihazda henüz denenmedi.
- Yedek alınabilir (Profil), geri yükleme ekranı yok.
- Uygulama içinde gizlilik politikası / KVKK aydınlatma ekranı yok; Play yayını için ayrıca hazırlanmalı.
- Portföy listesinde duruma göre (aktif / kapanmış) filtre yok.
- Android proje dosyaları (`flutter create` üretir), uygulama kimliği, imzalama ve simge henüz yok.
