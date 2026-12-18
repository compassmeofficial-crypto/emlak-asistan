// Tarayıcı demosu giriş noktası (yalnızca tasarım incelemesi için).
// Telefon uygulaması lib/main.dart ile çalışır; bu dosya ona dokunmaz.
//
// Derleme: flutter build web -t lib/main_web.dart
// Veri bellekte tutulur: sayfa yenilenince örnek veriye dönülür.
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'app_state.dart';
import 'db.dart';
import 'main.dart' show EmlakApp;
import 'models.dart';
import 'services/billing.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  databaseFactory = databaseFactoryFfiWebNoWebWorker;
  final db = await Db.open(path: inMemoryDatabasePath);
  final state = AppState(db);
  await state.load();
  await state.setAyar('ad', 'Ayşe Kaya');
  await state.setAyar('ofis', 'Kaya Emlak (demo)');
  await state.setAyar('telefon', '0532 111 22 33');
  // Demoda kayıt sınırı olmasın; ?plan=ucretsiz ile ücretsiz plan görülebilir.
  final ucretsizPlan = Uri.base.queryParameters['plan'] == 'ucretsiz';
  await state.setPro(!ucretsizPlan);
  await _ornekVeri(state);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider<BillingService>.value(
            value: BillingService(onProChanged: state.setPro)),
      ],
      child: const EmlakApp(),
    ),
  );
}

Future<void> _ornekVeri(AppState s) async {
  final bugun = DateTime.now();
  DateTime gun(int once) => bugun.subtract(Duration(days: once));

  final ali = Musteri(ad: 'Ali Yılmaz', telefon: '0533 222 11 00', tur: 'alici', asama: 'gosterim', kaynak: 'Tavsiye');
  final veli = Musteri(ad: 'Veli Demir', telefon: '0544 333 22 11', tur: 'satici', asama: 'aday', kaynak: 'İlan');
  final zeynep = Musteri(ad: 'Zeynep Arslan', telefon: '0555 444 33 22', tur: 'alici', asama: 'pazarlik', kaynak: 'Sosyal medya');
  final can = Musteri(ad: 'Can Öztürk', telefon: '0536 777 88 99', tur: 'alici', asama: 'aday', kaynak: 'Web sitesi');
  final selin = Musteri(ad: 'Selin Aksoy', telefon: '0537 123 45 67', tur: 'satici', asama: 'gosterim', kaynak: 'Tavsiye');
  for (final m in [ali, veli, zeynep, can, selin]) {
    await s.saveMusteri(m);
  }
  await s.saveTalep(Talep(musteriId: ali.id!, butceMin: 4000000, butceMax: 6000000, ilce: 'Kadıköy', odaMin: 3, m2Min: 100));
  await s.saveTalep(Talep(musteriId: zeynep.id!, butceMin: 1500000, butceMax: 3000000, ilce: 'Bodrum', m2Min: 300));

  await s.saveTalep(Talep(musteriId: can.id!, butceMin: 8000000, butceMax: 14000000, ilce: 'Bodrum', m2Min: 500));

  Mulk daire(String baslik, String mah, double fiyat, double m2, int oda, int kat, int yas, double lat, double lon,
          {String durum = 'aktif', double? kapanis, int? kapanisOnce, int? sahip}) =>
      Mulk(
        baslik: baslik, tur: 'daire', il: 'İstanbul', ilce: 'Kadıköy', mahalle: mah,
        fiyat: fiyat, m2: m2, oda: oda, kat: kat, toplamKat: 8, binaYasi: yas,
        asansor: true, otopark: yas < 10, enlem: lat, boylam: lon, durum: durum,
        kapanisFiyat: kapanis, kapanisTarih: kapanisOnce == null ? null : gun(kapanisOnce),
        sahipMusteriId: sahip, yetkiBitis: durum == 'aktif' ? bugun.add(const Duration(days: 12)) : null,
      );
  Mulk arsa(String baslik, String mah, double fiyat, double m2, double lat, double lon,
          {String durum = 'aktif', double? kapanis, int? kapanisOnce}) =>
      Mulk(
        baslik: baslik, tur: 'arsa', il: 'Muğla', ilce: 'Bodrum', mahalle: mah,
        fiyat: fiyat, m2: m2, enlem: lat, boylam: lon, durum: durum,
        kapanisFiyat: kapanis, kapanisTarih: kapanisOnce == null ? null : gun(kapanisOnce),
      );

  final liste = <Mulk>[
    daire('Moda deniz manzaralı 3+1', 'Caferağa', 5250000, 120, 3, 4, 5, 40.9877, 29.0260, sahip: veli.id),
    daire('Fenerbahçe bahçe katı 2+1', 'Fenerbahçe', 4100000, 95, 2, 0, 12, 40.9700, 29.0400),
    daire('Göztepe yeni bina 4+1', 'Göztepe', 7800000, 160, 4, 6, 1, 40.9780, 29.0580),
    daire('Kozyatağı kiralık 2+1', 'Kozyatağı', 35000, 90, 2, 3, 8, 40.9760, 29.0950),
    daire('Caferağa 3+1', 'Caferağa', 4950000, 115, 3, 3, 8, 40.9880, 29.0270,
        durum: 'satildi', kapanis: 4800000, kapanisOnce: 40),
    daire('Moda 3+1 satıldı', 'Caferağa', 5400000, 125, 3, 5, 4, 40.9870, 29.0250,
        durum: 'satildi', kapanis: 5300000, kapanisOnce: 75),
    daire('Moda 2+1 satıldı', 'Caferağa', 4300000, 100, 2, 2, 10, 40.9890, 29.0280,
        durum: 'satildi', kapanis: 4150000, kapanisOnce: 120),
    arsa('Gündoğan imarlı arsa', 'Gündoğan', 9000000, 600, 37.1050, 27.3260),
    arsa('Yalıkavak arsa', 'Yalıkavak', 12500000, 750, 37.1020, 27.2900),
    arsa('Gündoğan arsa satıldı', 'Gündoğan', 7200000, 500, 37.1040, 27.3250,
        durum: 'satildi', kapanis: 6900000, kapanisOnce: 60),
    arsa('Gündoğan arsa satıldı 2', 'Gündoğan', 8800000, 650, 37.1070, 27.3290,
        durum: 'satildi', kapanis: 8500000, kapanisOnce: 150),
    arsa('Türkbükü arsa satıldı', 'Türkbükü', 6200000, 480, 37.1100, 27.3300,
        durum: 'satildi', kapanis: 5900000, kapanisOnce: 200),
  ];
  liste.addAll([
    Mulk(baslik: 'Bağdat Caddesi dükkan', tur: 'isyeri', il: 'İstanbul', ilce: 'Kadıköy', mahalle: 'Suadiye',
        fiyat: 14500000, m2: 140, enlem: 40.9610, boylam: 29.0830, sahipMusteriId: selin.id,
        yetkiBitis: bugun.add(const Duration(days: 40)), notlar: 'Cadde üstü, 6 metre cephe (örnek kayıt)'),
    Mulk(baslik: 'Kaş butik otel (14 oda)', tur: 'isyeri', il: 'Antalya', ilce: 'Kaş', mahalle: 'Merkez',
        fiyat: 42000000, m2: 900, enlem: 36.2020, boylam: 29.6370,
        yetkiBitis: bugun.add(const Duration(days: 90)), notlar: 'Oda sayısı 14; gelir yöntemi için varsayım girilmeli (örnek kayıt)'),
    Mulk(baslik: 'Bodrum ada/parsel kayıtlı arsa', tur: 'arsa', il: 'Muğla', ilce: 'Bodrum', mahalle: 'Bitez',
        ada: '1827', parsel: '12', fiyat: 10800000, m2: 820, enlem: 37.0350, boylam: 27.3770,
        yetkiBitis: bugun.add(const Duration(days: 20)), notlar: 'Ada/parsel örnektir, gerçek parsel değildir'),
    Mulk(baslik: 'Çankaya 3+1 satılık', tur: 'daire', il: 'Ankara', ilce: 'Çankaya', mahalle: 'Kavaklıdere',
        fiyat: 6300000, m2: 135, oda: 3, kat: 5, toplamKat: 9, binaYasi: 6, asansor: true, otopark: true,
        enlem: 39.9030, boylam: 32.8600),
    Mulk(baslik: 'Alsancak 2+1 kiralık', tur: 'daire', il: 'İzmir', ilce: 'Konak', mahalle: 'Alsancak', islem: 'kiralik',
        fiyat: 28000, m2: 85, oda: 2, kat: 2, toplamKat: 5, binaYasi: 15, enlem: 38.4380, boylam: 27.1420),
  ]);
  for (final m in liste) {
    await s.saveMulk(m);
  }
}
