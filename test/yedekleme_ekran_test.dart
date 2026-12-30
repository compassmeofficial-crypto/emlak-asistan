// Yedekleme sayfası: durum, liste, parola onayı ve geri yükleme; yetkisiz kişi gelir, Excel ve yedeği açamaz.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/arac_kaydi.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/bugun.dart';
import 'package:emlak_asistan/masaustu/drive/drive.dart';
import 'package:emlak_asistan/masaustu/gelir.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/masaustu/kabuk.dart';
import 'package:emlak_asistan/masaustu/yedekleme.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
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
            home: const Scaffold(body: MasaustuKabuk()),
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

  /// Dosya ve veritabanı adımları sınamada ancak kare çizildikçe ilerler.
  Future<void> bekleKadar(WidgetTester t, bool Function() f) async {
    for (var i = 0; i < 1500 && !f(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(f(), isTrue);
    await bekle(t, 4);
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

  testWidgets('yedek alınır, yanlış parola geri yüklemez, doğru parola ofisi geri getirir', (t) async {
    await hazirla(t, const Size(1366, 768));
    await bekle(t);
    kabuk(t).sec(MS.yedekleme);
    await bekle(t);
    expect(find.byType(MYedekleme), findsOneWidget);
    expect(find.text(L.t('masaustu.yedek_yok')), findsWidgets);
    await cek(t, 'yedek_bos');
    await t.tap(find.text(L.t('yedekleme.simdi')));
    await bekleKadar(t, () => find.text(L.t('yedekleme.guncel')).evaluate().isNotEmpty);
    expect(find.text(L.t('yedekleme.guncel')), findsOneWidget);
    expect(find.text(L.t('profile.geri_yukle')), findsOneWidget);
    await cek(t, 'yedek_dolu');

    await t.runAsync(() => s.deleteMulk(s.mulkler.first.id!));
    expect(s.mulkler, hasLength(5));
    await t.tap(find.text(L.t('profile.geri_yukle')));
    await bekleKadar(t, () => find.byType(GeriYukleOnayi).evaluate().isNotEmpty);
    final onay = find.descendant(of: find.byType(GeriYukleOnayi), matching: find.text(L.t('profile.geri_yukle')));
    await t.enterText(find.descendant(of: find.byType(GeriYukleOnayi), matching: find.byType(TextField)), 'YANLIS');
    await t.tap(onay);
    await bekleKadar(t, () => find.text(L.t('yedekleme.parola_yanlis')).evaluate().isNotEmpty);
    await cek(t, 'yedek_onay');
    expect(s.mulkler, hasLength(5));
    await t.enterText(
      find.descendant(of: find.byType(GeriYukleOnayi), matching: find.byType(TextField)),
      'ORNEK-PAROLA',
    );
    await t.tap(onay);
    // "Geri yükleme öncesi" yedeği, geri yükleme bitmeden listeye girer; ikisi de beklenir.
    await bekleKadar(
      t,
      () => s.mulkler.length == 6 && find.textContaining(L.t('yedekleme.tur_geri')).evaluate().isNotEmpty,
    );
    expect(s.mulkler, hasLength(6));
    expect(find.byType(GeriYukleOnayi), findsNothing);
    expect(find.textContaining(L.t('yedekleme.tur_geri')), findsOneWidget);
    await cek(t, 'yedek_sonra');
    kabuk(t).sec(MS.profil);
    await bekle(t);
    await cek(t, 'yedek_profil');
    await t.pumpWidget(const SizedBox());
    TelSunucu.ornek.durdur().ignore();
    AgMotor.ornek.sifirla().ignore();
    await bekle(t);
  });

  testWidgets('Drive kartı: bağlı değil, bağlı, sorunlu', (t) async {
    await hazirla(t, const Size(1366, 900));
    final d = Drive.ornek..kimlik = 'ornek';
    addTearDown(() => d.kimlik = '');
    var alindi = false;
    AgMotor.ornek.yedekle(tur: 'oto').then((_) => alindi = true).ignore();
    await bekleKadar(t, () => alindi);
    kabuk(t).sec(MS.yedekleme);
    await bekle(t);
    expect(find.text(L.t('drive.bagla')), findsOneWidget);
    await cek(t, 'drive_yok');
    d.sinamaDurumu({
      'anahtar': 'x',
      'eposta': 'ornek.ofis@gmail.com',
      'son': DateTime(2026, 12, 29, 23, 4).toIso8601String(),
    });
    await bekle(t);
    expect(find.text(L.t('drive.gonder')), findsOneWidget);
    expect(find.textContaining('ornek.ofis@gmail.com'), findsOneWidget);
    await cek(t, 'drive_bagli');
    d.sinamaDurumu({'anahtar': 'x', 'eposta': 'ornek.ofis@gmail.com', 'hata': 'izin'});
    await bekle(t);
    expect(find.text(L.t('drive.hata_izin')), findsOneWidget);
    expect(find.text(L.t('drive.bagla')), findsOneWidget);
    await cek(t, 'drive_izin');
    d.sinamaDurumu({'anahtar': 'x', 'eposta': 'ornek.ofis@gmail.com'}, ilerleme: 0.42);
    await bekle(t);
    expect(find.textContaining('%42'), findsOneWidget);
    await cek(t, 'drive_gidiyor');
    d.sinamaDurumu({});
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [1280.0, 1366.0, 1536.0, 1920.0]) {
    testWidgets('${w.toInt()} genişlikte Portföy başlığı ve fiyat kesilmez', (t) async {
      await hazirla(t, Size(w, 860));
      await bekle(t);
      final b = find.descendant(of: find.byType(MBugun), matching: find.text(L.t('main.portfoy')));
      final yazi = t.renderObject<RenderParagraph>(find.descendant(of: b, matching: find.byType(RichText)));
      expect(yazi.size.height, lessThan(30), reason: '$w başlık tek satır');
      final fiyat = find.descendant(of: find.byType(MBugun), matching: find.textContaining('12.500.000'));
      expect(fiyat, findsWidgets);
      await cek(t, 'bugun_${w.toInt()}');
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('yetkisiz danışman gelir, belgeler, Excel ve yedeği hiçbir yoldan açamaz', (t) async {
    await hazirla(t, const Size(1366, 768));
    await t.runAsync(() async {
      await s.setAyar('ag_mod', 'bagli');
      await s.setAyar('ag_rol', 'danisman');
      await s.setAyar('ag_yetkiler', '{"mulk_duzenle":true,"toplu_mesaj":false,"kira":false}');
    });
    await bekle(t);
    expect(AgMotor.ornek.yetkili('gelir'), isFalse);
    expect(find.text(L.t('masaustu.excel_aktar')), findsNothing);
    for (final i in [MS.gelir, MS.belgeler, MS.yedekleme]) {
      kabuk(t).sec(i);
      await bekle(t, 3);
    }
    expect(find.byType(MGelir), findsNothing);
    expect(find.byType(MYedekleme), findsNothing);
    for (final id in ['gelir', 'excel', 'yedek', 'toplu_mesaj', 'kira', 'sozlesme']) {
      expect(Arac.kapi!(id), isTrue, reason: id);
    }
    expect(Arac.kapi!('randevu'), isFalse);
    await t.pumpWidget(const SizedBox());
    expect(Arac.kapi, isNull);
  });
}
