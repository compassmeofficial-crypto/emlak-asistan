// Aura'nın rehberli turu: bütün duraklar gezilir, örnek kayıtlar gerçek ofise karışmaz, şakalar turu kilitlemez.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/asistan/asistan_ui.dart';
import 'package:emlak_asistan/masaustu/aura/aura_oynatici.dart';
import 'package:emlak_asistan/masaustu/aura/aura_tur.dart';
import 'package:emlak_asistan/masaustu/aura/tur_hedef.dart';
import 'package:emlak_asistan/masaustu/bugun.dart';
import 'package:emlak_asistan/masaustu/kabuk.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _resim = Platform.environment['RESIM_KLASORU'] ?? '';

void main() {
  setUpAll(initializeDateFormatting);
  late Directory kok;
  late AppState s;
  final ekran = GlobalKey();

  Future<void> hazirla(WidgetTester t, {Size boy = const Size(1366, 768)}) async {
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
      if (_resim.isNotEmpty) await y('MaterialIcons', [Platform.environment['IKON_YAZISI']!]);
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('tur_');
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
    // Testte harita karoları inmez; bunun hatası turla ilgili değil.
    final eski = FlutterError.onError;
    FlutterError.onError = (d) => '${d.exception}'.contains('openstreetmap') ? null : eski?.call(d);
    addTearDown(() => FlutterError.onError = eski);
    await t.pumpWidget(
      RepaintBoundary(
        key: ekran,
        child: ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: tasarimTemasi(koyu: true),
            home: const Scaffold(body: MasaustuKabuk()),
          ),
        ),
      ),
    );
  }

  /// Kareler gerçek zamanda çözülür; ekran saati ayrı ilerler.
  Future<void> bekle(WidgetTester t, double sn) async {
    for (var i = 0; i < sn * 30; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 33));
    }
  }

  Future<void> kadar(WidgetTester t, bool Function() f, String ne) async {
    for (var i = 0; i < 900 && !f(); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 33));
    }
    expect(f(), isTrue, reason: ne);
  }

  Future<void> cek(WidgetTester t, String ad) async {
    if (_resim.isEmpty) return;
    await t.runAsync(() async {
      final r = await (ekran.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      await File(
        '$_resim/$ad.png',
      ).writeAsBytes((await r.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  bool var_(String k) =>
      k.endsWith('_b')
          ? find.byKey(ValueKey('tur-balon-${k.substring(5, k.length - 2)}')).evaluate().isNotEmpty
          : find.text(L.t(k)).evaluate().isNotEmpty;

  testWidgets('tur ilk açılışta başlar, bütün durakları gezer, örnek kayıtlar gerçek ofise geçmez', (t) async {
    await hazirla(t);
    await t.pump();
    expect(TurDurumu.acik.value, isTrue);
    final gorulen = <String>[];
    for (final d in ['selam', 'musteri', 'portfoy', 'harita', 'ajanda', 'piyasa', 'yedek', 'son']) {
      await kadar(t, () => var_('aura.${d}_b'), d);
      gorulen.add(d);
      await bekle(t, 2.2);
      await cek(t, 'tur_$d');
      if (d == 'portfoy') {
        expect(TurDurumu.ornek.value!.mulkler, hasLength(5));
        expect(find.descendant(of: find.byType(MBugun), matching: find.textContaining('Bodrum')), findsWidgets);
        expect(s.mulkler, isEmpty);
      }
      await t.tap(find.text(L.t(d == 'son' ? 'aura.basla' : 'aura.ileri')), warnIfMissed: false);
      await t.pump();
    }
    await bekle(t, 1.2);
    expect(find.byType(AuraTuru), findsNothing);
    expect(TurDurumu.ornek.value, isNull);
    expect(s.ayar['aura_tur'], '1');
    expect(s.mulkler, isEmpty);
    expect(await t.runAsync(() => s.db.all('mulk')), isEmpty);
    // Asistanın tanıtımı kendini ikinci kez tanıtmaz, indirme adımından sürer.
    expect(find.byType(AsistanKatmani), findsOneWidget);
    expect(find.text(L.t('asistan.tanitim_baslik')), findsNothing);
    expect(find.text(L.t('asistan.t2_baslik')), findsOneWidget);
    await cek(t, 'tur_sonra');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('fare yaklaşınca dört ayrı tepki, tıklayınca düşme; her an turdan çıkılabilir', (t) async {
    await hazirla(t);
    await kadar(t, () => var_('aura.selam_b'), 'selam');
    await t.tap(find.text(L.t('aura.ileri')));
    await kadar(t, () => var_('aura.musteri_b'), 'müşteri');
    await bekle(t, 5);
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(5, 5));
    addTearDown(g.removePointer);
    // Aura'nın başı
    final o = AuraOynatici.sinamaSon!;
    const olcek = 768 * .47 / 541;
    Offset bas() => Offset(o.x * olcek, 768 - 6 - 488 * olcek);
    Future<void> yaklas() async {
      await g.moveTo(const Offset(5, 5));
      await kadar(t, () => o.klip == 'dinlen', 'dinlensin');
      await bekle(t, .3);
      TurDurumu.sinamaBeklemesiz = true;
      await g.moveTo(bas() + const Offset(-25, 0));
      await t.pump();
    }

    // Yanından geçip "İleri"ye gitmek ve balonun üstünde durmak şaka saymaz.
    TurDurumu.sinamaBeklemesiz = true;
    await kadar(t, () => o.klip == 'dinlen', 'dinlensin');
    final ileri = t.getCenter(find.text(L.t('aura.ileri')));
    for (var i = 0; i <= 10; i++) {
      await g.moveTo(Offset.lerp(bas() + const Offset(-60, 90), ileri, i / 10)!);
      await t.pump(const Duration(milliseconds: 25));
    }
    await bekle(t, 1);
    expect(o.klip, 'dinlen');
    expect(var_('aura.kis'), isFalse);
    await yaklas();
    await kadar(t, () => var_('aura.kis'), 'kış kış');
    await bekle(t, .4);
    await cek(t, 'saka_1');
    await kadar(t, () => var_('aura.sinek_sandim'), 'sinek sandım');
    await kadar(t, () => !var_('aura.sinek_sandim'), 'söz biter');
    await yaklas();
    await kadar(t, () => var_('aura.uzak_tut'), 'uzak tutar mısınız');
    await bekle(t, .6);
    await cek(t, 'saka_2');
    await kadar(t, () => !var_('aura.uzak_tut') && !var_('aura.neyse'), 'söz biter');
    await yaklas();
    await kadar(t, () => o.klip == 'sinek3', 'üçüncü');
    await kadar(t, () => o.klip == 'dinlen', 'biter');
    await bekle(t, .6);
    await yaklas();
    await kadar(t, () => var_('aura.sustur'), 'blöf düğmesi');
    await bekle(t, 1.8);
    await cek(t, 'saka_4');
    await t.tap(find.text(L.t('aura.sustur')));
    await kadar(t, () => var_('aura.blof'), 'blöf');
    await kadar(t, () => find.text(L.t('aura.saka', {'a': L.t('aura.atla')})).evaluate().isNotEmpty, 'şaka');
    expect(TurDurumu.acik.value, isTrue);
    await kadar(t, () => o.klip == 'dinlen', 'dinlen');
    await bekle(t, 2.8);

    await t.tapAt(Offset(bas().dx, 700));
    await kadar(t, () => o.klip == 'dus', 'düşer');
    await bekle(t, 2);
    await cek(t, 'saka_dus');
    // Şakanın ortasında çıkış.
    await t.tap(find.textContaining('✕'));
    await kadar(t, () => find.byType(AuraTuru).evaluate().isEmpty, 'tur kapanır');
    expect(s.ayar['aura_tur'], '1');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Aura el sallarken gövdesine gelip duran fareyi de fark eder; duran fareye bir kez tepki verir', (t) async {
    await hazirla(t);
    await kadar(t, () => var_('aura.selam_b'), 'selam');
    TurDurumu.sinamaBeklemesiz = true;
    final o = AuraOynatici.sinamaSon!;
    const olcek = 768 * .47 / 541;
    await kadar(t, () => o.klip == 'selam', 'el sallar');
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(5, 5));
    addTearDown(g.removePointer);
    // Bel hizası; fare bundan sonra hiç oynamaz.
    await g.moveTo(Offset(o.x * olcek + 20, 768 - 6 - 300 * olcek));
    await kadar(t, () => var_('aura.kis'), 'duran fareyi fark eder');
    await kadar(t, () => o.klip == 'dinlen', 'şaka biter');
    await bekle(t, 3);
    expect(o.klip, 'dinlen');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('gerçek beklemelerle: her durakta gelen fareye birkaç saniye içinde tepki verir', (t) async {
    await hazirla(t);
    // Öbür testlerdeki kolaylık kapalı; ekran saati de gerçek saatle birlikte ilerler.
    TurDurumu.sinamaBeklemesiz = false;
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(5, 5));
    addTearDown(g.removePointer);
    const olcek = 768 * .47 / 541;
    for (final (d, soz) in [('selam', 'aura.kis'), ('musteri', 'aura.uzak_tut')]) {
      await kadar(t, () => var_('aura.${d}_b'), d);
      final o = AuraOynatici.sinamaSon!;
      await g.moveTo(Offset(o.x * olcek + 25, 768 - 6 - 330 * olcek));
      // Ekran saatiyle geçen süre.
      var sn = 0.0;
      while (!var_(soz) && sn < 12) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await t.pump(const Duration(milliseconds: 33));
        sn += .033;
      }
      // ignore: avoid_print
      print('TEPKI $d ${var_(soz) ? sn.toStringAsFixed(1) : 'YOK'}');
      expect(var_(soz), isTrue, reason: '$d durağında tepki yok');
      expect(sn, lessThan(5), reason: '$d durağında çok geç');
      await g.moveTo(const Offset(5, 5));
      await kadar(t, () => o.klip == 'dinlen', 'dinlensin');
      await t.tap(find.text(L.t('aura.ileri')), warnIfMissed: false);
      await t.pump();
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('hızlı ileri basınca ve pencere küçülünce takılmaz; Esc çıkar', (t) async {
    await hazirla(t, boy: const Size(1920, 1080));
    await kadar(t, () => var_('aura.selam_b'), 'selam');
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await bekle(t, .25);
    }
    await kadar(t, () => var_('aura.harita_b'), 'harita');
    expect(AuraOynatici.sinamaSon!.klip, isIn(['goster', 'durgoster', 'tut']), reason: 'varmadan anlatmaz');
    await bekle(t, 2);
    await cek(t, 'tur_buyuk');
    t.view.physicalSize = const Size(1280, 720);
    await bekle(t, .4);
    expect(var_('aura.harita_b'), isFalse, reason: 'yeniden yerine yürür');
    await kadar(t, () => var_('aura.harita_b'), 'harita');
    expect(AuraOynatici.sinamaSon!.klip, isIn(['goster', 'durgoster', 'tut', 'dinlen']));
    await bekle(t, 2);
    await cek(t, 'tur_kucuk');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await bekle(t, 1.2);
    expect(find.byType(AuraTuru), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
