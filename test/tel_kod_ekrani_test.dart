// Menünün sol altındaki eşleştirme karekodu: tıklanınca büyür, önce yayındaki telefonların okuduğu kod görünür.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/masaustu/kabuk.dart';
import 'package:emlak_asistan/masaustu/kurulum/sihirbaz.dart' show IstekKarti;
import 'package:emlak_asistan/masaustu/tel/eslesme_hatirlatma.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/masaustu/tel/tel_ui.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Boş değilse ekran resimleri buraya yazılır.
final _resim = Platform.environment['RESIM_KLASORU'] ?? '';

void main() {
  setUpAll(initializeDateFormatting);
  late Directory kok;
  late AppState s;
  final kok2 = GlobalKey();

  Future<void> hazirla(WidgetTester t, Size boy) async {
    t.view.physicalSize = boy;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Renk.koyu = true;
    await t.runAsync(() async {
      Future<void> y(String a, List<String> f) async {
        final l = FontLoader(a);
        for (final x in f) {
          l.addFont(Future.value(ByteData.sublistView(File(x).readAsBytesSync())));
        }
        await l.load();
      }

      for (final a in ['DejaVu', 'Roboto', 'Segoe UI']) {
        await y(a, ['assets/fonts/DejaVuSans.ttf', 'assets/fonts/DejaVuSans-Bold.ttf']);
      }
      await y('DejaVuSerif', ['assets/fonts/DejaVuSerif.ttf', 'assets/fonts/DejaVuSerif-Bold.ttf']);
      if (_resim.isNotEmpty) await y('MaterialIcons', [Platform.environment['IKON_YAZISI']!]);
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('ye_');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => kok.path,
      );
      FotoDeposu.klasoruUnut();
      s = AppState(await Db.open(path: p.join(kok.path, 'h.db')));
      await s.load();
      await s.setPro(true);
      await s.setAyar('ad', 'Örnek Yönetici');
      await s.setAyar('ofis', 'Örnek Emlak');
      await s.setAyar('asistan_tanitim', '1');
      await s.setAyar('aura_tur', '1');
      await s.setAyar('giris_kullanici', 'patron');
      await Giris.sifreKaydet(s, 'ORNEK-PAROLA');
      for (var i = 0; i < 6; i++) {
        await s.saveMulk(
          Mulk(baslik: 'Deniz manzaralı daire $i', fiyat: 12500000, il: 'Muğla', ilce: 'Bodrum', m2: 100),
        );
      }
      AgMotor.ornek.kokKlasor = kok;
      await AgMotor.ornek.baslat(s);
    });
    addTearDown(() async {
      await t.runAsync(() async {
        await AgMotor.ornek.sifirla();
        await s.db.db.close();
        await kok.delete(recursive: true);
      });
    });
    await t.pumpWidget(
      RepaintBoundary(
        key: kok2,
        child: MultiProvider(
          providers: [ChangeNotifierProvider.value(value: s)],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: tasarimTemasi(koyu: true),
            home: const Scaffold(body: IstekKarti(child: MasaustuKabuk())),
          ),
        ),
      ),
    );
  }

  Future<void> bekle(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> cek(WidgetTester t, String ad) async {
    if (_resim.isEmpty) return;
    await t.runAsync(() async {
      final r = await (kok2.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      await File(
        '$_resim/$ad.png',
      ).writeAsBytes((await r.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  MasaustuKabukState kabuk(WidgetTester t) => t.state(find.byType(MasaustuKabuk));

  testWidgets('menüdeki karekoda tıklanınca büyük kod açılır', (t) async {
    await hazirla(t, const Size(1280, 720));
    await t.runAsync(() async {
      await s.setAyar('yetki_no', '1234567');
      await TelSunucu.ornek.baslat(s);
    });
    await bekle(t);
    kabuk(t).sec(MS.profil);
    await bekle(t);
    await cek(t, 'kod1');
    await t.tap(find.text(L.t('tel.qr_buyut')), warnIfMissed: true);
    await bekle(t);
    await cek(t, 'kod2');
    expect(find.byType(EslesmePenceresi), findsOneWidget);
    expect(find.text(L.t('tel.hat_bugun')), findsNothing);
    // Menüde de pencerede de önce, telefonun kendi kamerasının açtığı kod.
    expect(t.widgetList<Karekod>(find.byType(Karekod)).map((k) => k.veri), everyElement(TelSunucu.ornek.karekod));
    expect(TelSunucu.ornek.karekod, startsWith('https://compasspro.com.tr/eslestir#'));
    await t.tap(find.text(L.t('tel.qr_s_uygulama')));
    await bekle(t, 3);
    expect(t.widgetList<Karekod>(find.byType(Karekod)).map((k) => k.veri), contains(TelSunucu.ornek.eskiKarekod));
    await t.runAsync(TelSunucu.ornek.durdur);
    await t.pumpWidget(const SizedBox());
  });

  Future<void> sunucuAc(WidgetTester t, {bool profil = true}) async {
    await t.runAsync(() async {
      if (profil) await s.setAyar('yetki_no', '1234567');
      await TelSunucu.ornek.baslat(s);
    });
    await bekle(t);
  }

  Future<void> bitir(WidgetTester t) async {
    await t.runAsync(TelSunucu.ornek.durdur);
    await t.pumpWidget(const SizedBox());
  }

  Future<void> sure(WidgetTester t, Duration d) async {
    for (var i = 0; i < d.inSeconds ~/ 20; i++) {
      await t.pump(const Duration(seconds: 20));
    }
    await bekle(t, 3);
  }

  final pencere = find.byType(EslesmePenceresi);
  String gorunen(WidgetTester t) =>
      t.widget<Karekod>(find.descendant(of: pencere, matching: find.byType(Karekod)).first).veri;

  testWidgets('telefon eşleşmemişse 10 dakika kullanımda hatırlatır; bugün gösterme denince o gün susar', (t) async {
    await hazirla(t, const Size(1440, 860));
    await sunucuAc(t);
    expect(TelSunucu.ornek.eslesmemis, isTrue);
    await sure(t, const Duration(minutes: 9));
    expect(pencere, findsNothing);
    await sure(t, const Duration(minutes: 1, seconds: 20));
    expect(pencere, findsOneWidget);
    expect(gorunen(t), TelSunucu.ornek.karekod);
    await cek(t, 'hat1');
    await t.tap(find.text(L.t('tel.hat_bugun')));
    await t.pump();
    await t.tap(find.text(L.t('tel.hat_sonra')));
    await bekle(t, 4);
    expect(pencere, findsNothing);
    final g = DateTime.now();
    expect(s.ayar['tel_hatirlatma_sus'], '${g.year}-${g.month}-${g.day}');
    // Program yeniden açılsa da o gün çıkmaz; ertesi gün (kayıtlı gün eskiyince) yine çıkar.
    await t.pumpWidget(const SizedBox());
    Future<void> yenidenAc() => t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: tasarimTemasi(koyu: true), home: const Scaffold(body: MasaustuKabuk())),
      ),
    );
    await yenidenAc();
    await sure(t, const Duration(minutes: 11));
    expect(pencere, findsNothing);
    await t.runAsync(() => s.setAyar('tel_hatirlatma_sus', '2026-12-31'));
    await sure(t, const Duration(minutes: 11));
    expect(pencere, findsOneWidget);
    await bitir(t);
  });

  testWidgets('üç sonuçsuz denemede uygulama içi koda döner, kameraya geri alınabilir; iki dakikada da döner', (t) async {
    await hazirla(t, const Size(1440, 860));
    await sunucuAc(t);
    await t.tap(find.text(L.t('tel.qr_buyut')));
    await bekle(t, 3);
    TelSunucu.ornek.basarisiz.value += 2;
    await bekle(t, 2);
    expect(find.text(L.t('tel.dus_baslik')), findsNothing);
    TelSunucu.ornek.basarisiz.value++;
    await bekle(t, 3);
    expect(find.text(L.t('tel.dus_baslik')), findsOneWidget);
    expect(gorunen(t), TelSunucu.ornek.eskiKarekod);
    await cek(t, 'hat2');
    await t.tap(find.text(L.t('tel.dus_geri')));
    await bekle(t, 3);
    expect(gorunen(t), TelSunucu.ornek.karekod);
    await t.pump(EslesmePenceresi.bekleme);
    await bekle(t, 3);
    expect(gorunen(t), TelSunucu.ornek.eskiKarekod);
    await bitir(t);
  });

  testWidgets('gerçek istekle: üç eski karekod denemesi kodu değiştirir; eşleşince pencere kapanır, bir daha çıkmaz', (t) async {
    await hazirla(t, const Size(1440, 860));
    await t.runAsync(() => s.setAyar('tel', '05000000001'));
    await sunucuAc(t);
    await sure(t, const Duration(minutes: 11));
    expect(pencere, findsOneWidget);
    HttpOverrides.global = null;
    Future<(int, Map<String, dynamic>)> gonder(String yol, String anahtar, Map<String, Object?> j, {String cihaz = 'ornek-telefon'}) async {
      final c = HttpClient()..badCertificateCallback = (_, _, _) => true;
      final r = await c.postUrl(Uri.parse('https://127.0.0.1:${TelSunucu.ornek.port}$yol'));
      r.headers
        ..set('x-tel-cihaz', cihaz)
        ..set('x-tel-anahtar', anahtar)
        ..set('x-tel-yetki', '1234567');
      r.add(utf8.encode(jsonEncode(j)));
      final y = await r.close();
      final m = await utf8.decoder.bind(y).join();
      c.close();
      return (y.statusCode, m.isEmpty ? <String, dynamic>{} : jsonDecode(m) as Map<String, dynamic>);
    }

    await t.runAsync(() async {
      for (var i = 0; i < 3; i++) {
        expect((await gonder('/tel/tanis', 'eski-anahtar', {})).$1, 401);
      }
    });
    await bekle(t, 3);
    expect(gorunen(t), TelSunucu.ornek.eskiKarekod);
    final anahtar = TelSunucu.ornek.anahtar;
    final tanis = (await t.runAsync(
      () => gonder('/tel/tanis', anahtar, {'kisi': s.adSoyad, 'ofis': s.ofis, 'tel': s.telefon, 'telefon': 'Örnek telefon'}),
    ))!;
    expect(tanis.$1, 200);
    await bekle(t, 3);
    expect(find.byType(TelEslesmePenceresi), findsOneWidget);
    (int, Map<String, dynamic>)? esle;
    await t.runAsync(() async {
      gonder('/tel/esle', anahtar, {'talep': tanis.$2['talep'], 'kendi': true}).then((x) => esle = x);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await bekle(t, 2);
    await t.tap(find.text(L.t('tel.eslestir_dugme')).last);
    await bekle(t, 6);
    expect(esle?.$1, 200);
    expect(TelSunucu.ornek.eslesmemis, isFalse);
    expect(pencere, findsNothing);
    expect(find.byType(TelEslesmePenceresi), findsNothing);
    expect(t.takeException(), isNull);
    await bekle(t, 60);
    await sure(t, const Duration(minutes: 11));
    expect(pencere, findsNothing);

    // Eşleşmiş telefon varken ikinci telefon eşleşince de açık karekod penceresi kapanır.
    await t.tap(find.text(L.t('tel.qr_buyut')));
    await bekle(t, 3);
    expect(pencere, findsOneWidget);
    final a2 = TelSunucu.ornek.anahtar;
    await t.runAsync(() async {
      final (_, j) = await gonder('/tel/tanis', a2, {'kisi': s.adSoyad, 'ofis': s.ofis, 'tel': s.telefon, 'telefon': 'İkinci telefon'}, cihaz: 'ikinci');
      gonder('/tel/esle', a2, {'talep': j['talep'], 'kendi': true}, cihaz: 'ikinci');
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await bekle(t, 2);
    await t.tap(find.text(L.t('tel.eslestir_dugme')).last);
    await bekle(t, 6);
    expect(pencere, findsNothing);
    expect(t.takeException(), isNull);
    await bekle(t, 60);
    await bitir(t);
  });

  testWidgets('profil eksikse karekod yerine profile gönderir', (t) async {
    await hazirla(t, const Size(1440, 860));
    await sunucuAc(t, profil: false);
    await sure(t, const Duration(minutes: 11));
    expect(pencere, findsOneWidget);
    expect(find.descendant(of: pencere, matching: find.byType(Karekod)), findsNothing);
    await cek(t, 'hat3');
    await t.tap(find.text(L.t('tel.hat_profil')));
    await bekle(t, 4);
    expect(pencere, findsNothing);
    await bitir(t);
  });

  testWidgets('pencere 20 dilde küçük ekranda da taşmaz', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(L.sinamaDosyadan);
    Map<String, String> oku(String k) =>
        (json.decode(File('assets/l10n/$k.json').readAsStringSync()) as Map).cast<String, String>();
    for (final d in kDiller) {
      L.sinamaYukle(d.kod, oku('tr'), oku(d.kod));
      for (final boy in const [Size(1024, 600), Size(700, 560)]) {
        t.view.physicalSize = boy;
        for (final yol in EslesmeYolu.values) {
          for (final kod in ['https://compasspro.com.tr/eslestir#k2=ornek', '']) {
            await t.pumpWidget(
              MaterialApp(
                home: Directionality(
                  textDirection: d.sagdanSola ? ui.TextDirection.rtl : ui.TextDirection.ltr,
                  child: EslesmeGorunumu(
                    kamera: kod,
                    uygulama: kod,
                    yol: yol,
                    onYol: (_) {},
                    onProfil: () {},
                    onKapat: () {},
                    bugunGosterme: false,
                  ),
                ),
              ),
            );
            expect(t.takeException(), isNull, reason: '${d.kod} $boy $yol');
          }
        }
      }
    }
  });
}
