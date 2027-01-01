// Bölge Karnesi: harita verisi doğru okunur, denize uzaklık çizgiye ölçülür, ekranlar 20 dilde taşmaz.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/bolge_karnesi.dart';
import 'package:emlak_asistan/cevre_analizi.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kat_bolgesi.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:emlak_asistan/yer_bilgisi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const e0 = 37.0, b0 = 27.0;
// 0.001 derece enlem ≈ 111 m
const cevap = '''
{"elements":[
 {"type":"node","lat":37.003,"lon":27.0,"tags":{"amenity":"school","name":"Örnek İlkokulu"}},
 {"type":"way","center":{"lat":37.0032,"lon":27.0},"tags":{"amenity":"school","name":"Örnek İlkokulu"}},
 {"type":"node","lat":37.005,"lon":27.0,"tags":{"amenity":"kindergarten"}},
 {"type":"node","lat":37.002,"lon":27.0,"tags":{"amenity":"pharmacy"}},
 {"type":"node","lat":37.001,"lon":27.0,"tags":{"shop":"supermarket"}},
 {"type":"way","center":{"lat":37.004,"lon":27.0},"tags":{"leisure":"park"}},
 {"type":"node","lat":37.002,"lon":27.0,"tags":{"leisure":"playground"}},
 {"type":"node","lat":37.003,"lon":27.0,"tags":{"amenity":"cafe"}},
 {"type":"node","lat":37.004,"lon":27.0,"tags":{"amenity":"atm"}},
 {"type":"way","bounds":{},"geometry":[null,{"lat":36.99,"lon":26.9},{"lat":36.99,"lon":27.1},null,{"lat":37.0,"lon":27.2}],
  "tags":{"natural":"coastline"}}
]}''';

BolgeKarnesi ornek({bool deniz = true, KatDurumu kat = KatDurumu.belirsiz}) => BolgeKarnesi(
      {
        'okul': const CevreOgesi(4, 350),
        'saglik': const CevreOgesi(2, 600),
        'eczane': const CevreOgesi(3, 280),
        'market': const CevreOgesi(6, 150),
        'ulasim': const CevreOgesi(0, null),
        'park': const CevreOgesi(3, 220),
        'plaj': CevreOgesi(deniz ? 1 : 0, deniz ? 900 : null),
        'yeme': const CevreOgesi(128, 40),
        'banka': const CevreOgesi(14, 180),
      },
      const [
        KarneOkulu('Örnek İlkokulu', 'okul', 350),
        KarneOkulu('', 'anaokulu', 650),
        KarneOkulu('Örnek Üniversitesi Uygulamalı Bilimler Yüksekokulu Yerleşkesi', 'universite', 800),
      ],
      deniz ? 2400 : null,
      YerBilgisi(
        mahalle: 'Yeniköy Mahallesi',
        rakim: 85,
        egim: 12,
        gorus: 3,
        gorus5: 24,
        kat: kat,
        dikkat: const [('koruma', 0), ('anayol', 120), ('copluk', 640), ('sanayi', 780)],
      ),
    );

void main() {
  test('okullar bir kez sayılır, uzaklık sırasında; deniz kıyı çizgisinin ortasına ölçülür', () {
    final k = BolgeKarnesi.coz(cevap, e0, b0);
    expect(k.okullar.length, 2);
    expect(k.okullar.first.ad, 'Örnek İlkokulu');
    expect(k.okullar.first.uzak, closeTo(334, 3));
    expect(k.okullar.last.tur, 'anaokulu');
    expect(k.ogeler['okul']!.sayi, 2);
    expect(k.ogeler['eczane']!.sayi, 1);
    expect(k.ogeler['saglik']!.sayi, 0);
    expect(k.dolular.map((s) => s.$1), ['deniz', 'okul', 'eczane', 'market', 'park', 'yeme', 'banka']);
    expect(k.ogeler['park']!.sayi, 2);
    expect(k.ogeler['park']!.enYakin, closeTo(222, 3));
    expect(k.ogeler['plaj']!.sayi, 0);
    expect(k.satirlar.map((s) => s.$1), contains('plaj')); // denizi olan yerde 0 da yazılır
    // Kıyının köşe noktaları 9 km uzakta, çizgi ise 1,1 km güneyde.
    expect(k.deniz, closeTo(1106, 10));
  });

  test('kıyı yoksa deniz satırı çıkmaz; yarım cevap karne sayılmaz', () {
    final k = BolgeKarnesi.coz('{"elements":[]}', e0, b0);
    expect(k.deniz, isNull);
    expect(k.satirlar.map((s) => s.$1), isNot(contains('deniz')));
    expect(k.satirlar.map((s) => s.$1), isNot(contains('plaj')));
    expect(() => BolgeKarnesi.coz('{"elements":[],"remark":"runtime error: timed out"}', e0, b0),
        throwsFormatException);
  });

  test('aynı nokta ikinci kez sunucuya sorulmaz; ticari kullanıma kapalı sunucu listede yok', () async {
    final eski = HttpOverrides.current;
    HttpOverrides.global = null; // test düzeni ağı kapatır; burada yerel sunucu gerekiyor
    addTearDown(() => HttpOverrides.global = eski);
    var sayi = 0;
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) {
      sayi++;
      r.response
        ..headers.contentType = ContentType('application', 'json', charset: 'utf-8')
        ..write(cevap)
        ..close();
    });
    final u = ['http://127.0.0.1:${srv.port}/a'];
    expect((await BolgeKarnesi.getir(e0, b0, sunucular: u))!.okullar.length, 2);
    await BolgeKarnesi.getir(e0, b0, sunucular: u);
    expect(sayi, 1);
    await srv.close(force: true);
    expect(CevreAnalizi.adresler.any((a) => a.contains('overpass-api.de') || a.contains('kumi')), isFalse);
    expect(BolgeKarnesi.sorgu(e0, b0), contains('coastline'));
  });

  group('ekran', () {
    late AppState s;
    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await initializeDateFormatting();
      for (final (ad, d) in [
        (Yazi.sans, ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']),
        (Yazi.serif, ['DejaVuSerif.ttf', 'DejaVuSerif-Bold.ttf']),
      ]) {
        final y = FontLoader(ad);
        for (final f in d) {
          y.addFont(rootBundle.load('assets/fonts/$f'));
        }
        await y.load();
      }
      s = AppState(await Db.open(path: inMemoryDatabasePath));
      await s.load();
    });
    tearDown(() async {
      await L.sec('tr');
      Renk.koyu = false;
    });

    Future<void> ac(WidgetTester w, Widget ekran, {bool koyu = false}) async {
      w.view.physicalSize = const Size(360, 1500);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.reset);
      Renk.koyu = koyu;
      await w.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: s,
        child: MaterialApp(
          key: UniqueKey(),
          theme: tasarimTemasi(koyu: koyu),
          locale: L.locale,
          supportedLocales: [for (final d in kDiller) Locale(d.kod)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: RepaintBoundary(key: const ValueKey('cek'), child: ekran),
        ),
      ));
      await w.pump(const Duration(milliseconds: 400));
    }

    Future<void> cek(WidgetTester w, String ad) async {
      if (!Platform.environment.containsKey('KARNE_CIKTI')) return;
      final r = w.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('cek')));
      await w.runAsync(() async {
        final i = await r.toImage(pixelRatio: 2);
        final b = await i.toByteData(format: ImageByteFormat.png);
        File('${Platform.environment['KARNE_CIKTI']}/$ad.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    testWidgets('kart ve karne ekranı 20 dilde taşmaz', (w) async {
      BolgeKarnesi.kaydet(38, 28, ornek());
      for (final d in kDiller) {
        await w.runAsync(() => L.sec(d.kod));
        await ac(
            w,
            Scaffold(
                body: ListView(padding: const EdgeInsets.all(12), children: const [
              KarneKarti(enlem: 38, boylam: 28, yer: 'Bodrum, Muğla', ucBoyut: true),
            ])));
        expect(w.takeException(), isNull, reason: '${d.kod} kart');
        expect(find.text(L.t('karne.gonder')), findsOneWidget);
        expect(find.text(rainaCore), findsOneWidget);
        final besinci = find.text(L.t('uc.kat', {'n': KatBolgesi.metre(5)}));
        expect(besinci, findsNothing);
        expect(find.text(L.t('karne.kat_notu')), findsOneWidget);
        if (d.kod == 'tr') await cek(w, 'kart-kapali');
        await w.tap(find.text(L.t('karne.daha_kat')));
        await w.pump(const Duration(milliseconds: 400));
        expect(besinci, findsOneWidget);
        expect(find.text(L.t('karne.daha_kat')), findsNothing);
        expect(find.text(L.t('karne.manzara_yuksek')), findsOneWidget);
        expect(find.text(L.t('karne.d_sanayi')), findsNothing); // kartta en yakın üçü
        if (const ['tr', 'de', 'ar'].contains(d.kod)) await cek(w, 'kart-${d.kod}');
        await ac(w, KarneEkrani(karne: ornek(), yer: 'Bodrum, Muğla'));
        expect(w.takeException(), isNull, reason: '${d.kod} ekran');
        expect(find.text(L.t('karne.d_sanayi')), findsOneWidget);
        if (const ['tr', 'ar'].contains(d.kod)) await cek(w, 'ekran-${d.kod}');
      }
      await w.runAsync(() => L.sec('tr'));
      await ac(w, KarneEkrani(karne: ornek(deniz: false), yer: 'Ankara'), koyu: true);
      expect(w.takeException(), isNull);
      expect(find.textContaining(L.t('karne.manzara')), findsNothing); // deniz uzakta
      await cek(w, 'ekran-koyu');
    });

    testWidgets('5. kat yüksek yerde kendiliğinden çıkar, sınırlı ilçede hiç çıkmaz', (w) async {
      for (final (kat, n) in [(KatDurumu.yuksek, 1), (KatDurumu.sinirli, 0)]) {
        await ac(w, KarneEkrani(karne: ornek(kat: kat), yer: 'X'));
        expect(find.text(L.t('uc.kat', {'n': KatBolgesi.metre(2)})), findsOneWidget);
        expect(find.text(L.t('uc.kat', {'n': KatBolgesi.metre(5)})), findsNWidgets(n));
        expect(find.text(L.t('karne.daha_kat')), findsNothing);
        expect(find.text(L.t('karne.kat_notu')), findsOneWidget);
        await cek(w, 'kat-${kat.name}');
      }
    });

    testWidgets('bağlantı yoksa hata ve yeniden deneme çıkar', (w) async {
      await ac(w, const Scaffold(body: KarneKarti(enlem: 39, boylam: 29, yer: 'X', ucBoyut: true)));
      expect(find.text(L.t('karne.yukleniyor')), findsOneWidget);
      await w.pump(const Duration(seconds: 1));
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await w.pump();
      await w.pump(const Duration(seconds: 40));
      expect(find.text(L.t('cevre.yenile')), findsOneWidget);
    });

    testWidgets('görsel ücretsizde Compass Pro imzasıyla, Pro\'da danışman bilgisiyle oluşur', (w) async {
      await w.runAsync(() async {
        for (final (dil, pro, deniz) in [('tr', false, true), ('tr', true, false), ('de', true, true), ('ar', true, true)]) {
          await L.sec(dil);
          final b = await KarneGorseli.olustur(ornek(deniz: deniz), 'Bodrum, Muğla',
              danisman: 'Ayşe Örnek', ofis: 'Örnek Gayrimenkul', telefon: '0500 000 00 00', yetkiNo: '0000000', pro: pro);
          expect(b.length, greaterThan(20000));
          final c = Platform.environment['KARNE_CIKTI'];
          if (c != null) File('$c/gorsel-$dil-$pro.png').writeAsBytesSync(b);
        }
      });
    });
  });
}
