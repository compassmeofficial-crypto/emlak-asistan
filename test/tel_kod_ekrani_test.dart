// Menünün sol altındaki eşleştirme karekodu: tıklanınca büyür, önce yayındaki telefonların okuduğu kod görünür.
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
    expect(find.byType(AlertDialog), findsOneWidget);
    // Menüde de pencerede de önce, telefonun kendi kamerasının açtığı kod.
    expect(t.widgetList<Karekod>(find.byType(Karekod)).map((k) => k.veri), everyElement(TelSunucu.ornek.karekod));
    expect(TelSunucu.ornek.karekod, startsWith('https://compasspro.com.tr/eslestir#'));
    await t.tap(find.text(L.t('tel.qr_s_uygulama')));
    await bekle(t, 3);
    expect(t.widgetList<Karekod>(find.byType(Karekod)).map((k) => k.veri), contains(TelSunucu.ornek.eskiKarekod));
    await t.runAsync(TelSunucu.ornek.durdur);
    await t.pumpWidget(const SizedBox());
  });
}
