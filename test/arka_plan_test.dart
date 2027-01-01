// Ana sekmelerin arka planı: seçim saklanır, temaya uyan görsel çizilir, yazı okunur, görsel telefona iner.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/arka_plan.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/main.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/profile_screen.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/tema_modu.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final bag = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState s;
  final cikti = Platform.environment['ARKA_CIKTI'];

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting();
    for (final (ad, d) in [(Yazi.sans, 'DejaVuSans'), (Yazi.serif, 'DejaVuSerif')]) {
      await (FontLoader(ad)
            ..addFont(rootBundle.load('assets/fonts/$d.ttf'))
            ..addFont(rootBundle.load('assets/fonts/$d-Bold.ttf')))
          .load();
    }
    if (Platform.environment['IC'] case final yol?) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(yol).readAsBytesSync()))))
          .load();
    }
    kok = await Directory.systemTemp.createTemp('arka_');
    bag.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
    await s.setAyar('yedek_bilgi_goruldu', '1');
    await s.saveMulk(Mulk(
        baslik: 'Örnek deniz manzaralı daire', tur: 'konut', il: 'Muğla', ilce: 'Bodrum', m2: 140, fiyat: 18500000));
    await s.saveMusteri(Musteri(ad: 'Örnek Alıcı', telefon: '0500 000 00 00'));
  });

  tearDown(() async {
    await ArkaPlan.sec(ArkaPlanSecimi.klasik);
    await TemaModu.sec(TemaSecimi.sistem);
    await L.sec('tr');
    Renk.koyu = false;
    bag.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null);
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Widget saglayici(Widget c) => MultiProvider(providers: [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<TelIstemci>.value(value: TelIstemci.ornek),
      ], child: RepaintBoundary(key: const ValueKey('cek'), child: c));

  Future<void> kapat(WidgetTester w) async {
    await w.pumpWidget(const SizedBox());
    for (var i = 0; i < 5; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await w.pump(const Duration(seconds: 11));
    }
  }

  Future<void> resimler(WidgetTester w) async {
    await w.runAsync(() async {
      for (final e in find.byType(Image).evaluate().toList()) {
        final r = (e.widget as Image).image;
        if (r is! NetworkImage) await precacheImage(r, e, onError: (_, __) {});
      }
    });
    await w.pump(const Duration(milliseconds: 700));
  }

  Future<void> cek(WidgetTester w, String ad) async {
    if (cikti == null) return;
    await resimler(w);
    await w.runAsync(() async {
      final r = w.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('cek')));
      final i = await r.toImage(pixelRatio: 1.5);
      File('$cikti/$ad.png')
          .writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  test('seçim saklanır, bozuk kayıt klasiğe döner', () async {
    await ArkaPlan.sec(ArkaPlanSecimi.dunya);
    final f = File(p.join(kok.path, 'arka_plan.txt'));
    expect(await f.readAsString(), 'dunya');
    await f.writeAsString('bodrum');
    await ArkaPlan.baslat();
    expect(ArkaPlan.secim, ArkaPlanSecimi.bodrum);
    expect(Renk.desenli, isTrue);
    await f.writeAsString('olmayan');
    await ArkaPlan.baslat();
    expect(ArkaPlan.secim, ArkaPlanSecimi.klasik);
    expect(Renk.desenli, isFalse);
  });

  test('zemindeki yazı her tasarımda ve iki temada okunur', () async {
    double l(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    double isik(double r, double g, double b) => 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b);
    Renk.desenli = true;
    for (final sec in ArkaPlanSecimi.values.skip(1)) {
      for (final koyu in [false, true]) {
        Renk.koyu = koyu;
        final veri = await rootBundle.load(sec.zemin(koyu: koyu));
        final kod = await ui.instantiateImageCodec(veri.buffer.asUint8List(veri.offsetInBytes, veri.lengthInBytes),
            targetWidth: 270);
        final b = (await (await kod.getNextFrame()).image.toByteData())!;
        for (final yazi in [Renk.soluk, Renk.lacivert]) {
          final y = isik(yazi.r, yazi.g, yazi.b);
          var az = 0, top = 0;
          for (var i = 0; i < b.lengthInBytes; i += 4) {
            final z = isik(b.getUint8(i) / 255, b.getUint8(i + 1) / 255, b.getUint8(i + 2) / 255);
            if ((math.max(y, z) + 0.05) / (math.min(y, z) + 0.05) < 4.5) az++;
            top++;
          }
          expect(az / top, lessThan(0.015), reason: '${sec.name} koyu=$koyu: zeminin %${100 * az / top} kadarında yazı zayıf');
        }
      }
    }
    Renk.desenli = false;
  });

  testWidgets('beş sekme, altı zemin, iki tema', (w) async {
    w.view.physicalSize = const Size(390, 844);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(saglayici(const EmlakApp(acilis: false)));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    for (final tema in [TemaSecimi.aydinlik, TemaSecimi.karanlik]) {
      await w.runAsync(() => TemaModu.sec(tema));
      for (final sec in ArkaPlanSecimi.values) {
        await w.runAsync(() => ArkaPlan.sec(sec));
        await w.pump();
        await w.pump(const Duration(seconds: 1));
        final koyu = tema == TemaSecimi.karanlik;
        final zemin = find.byKey(const ValueKey('arka-plan'), skipOffstage: false);
        if (sec == ArkaPlanSecimi.klasik) {
          expect(zemin, findsNothing);
        } else {
          expect(zemin, findsWidgets);
          for (final i in w.widgetList<Image>(zemin)) {
            expect((i.image as AssetImage).assetName, sec.zemin(koyu: koyu));
          }
        }
        for (var sekme = 0; sekme < (cikti == null ? 1 : 5); sekme++) {
          if (cikti != null) {
            await w.tap(find.byType(NavigationDestination).at(sekme));
            await w.pump();
            for (var i = 0; i < 12; i++) {
              await w.pump(const Duration(milliseconds: 100));
            }
          }
          await cek(w, '${sec.name}_${koyu ? 'koyu' : 'acik'}_$sekme');
        }
        expect(w.takeException(), isNull);
      }
    }
    await kapat(w);
  });

  testWidgets('profilden açılır, dokununca seçilir, görsel galeriye iner', (w) async {
    w.view.physicalSize = const Size(390, 844);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    final gelen = <(String, int)>[];
    bag.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('gal'), (c) async {
      if (c.method == 'putImage') {
        final a = c.arguments as Map;
        gelen.add((a['album'] as String, File(a['path'] as String).lengthSync()));
      }
      return null;
    });
    addTearDown(() => bag.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('gal'), null));
    await w.pumpWidget(saglayici(ListenableBuilder(
      listenable: Listenable.merge([ArkaPlan.ornek, TemaModu.ornek]),
      builder: (_, __) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tasarimTemasi(),
        darkTheme: tasarimTemasi(koyu: true),
        themeMode: TemaModu.themeMode,
        builder: (c, child) => TemaKoprusu(builder: (_) => child!),
        home: const ProfileScreen(),
      ),
    )));
    await w.pump(const Duration(seconds: 1));
    await w.scrollUntilVisible(find.text('Arka plan'), 200, scrollable: find.byType(Scrollable).first);
    await w.pump(const Duration(seconds: 1));
    await cek(w, 'profil');
    await w.tap(find.text('Arka plan'));
    await w.pumpAndSettle();
    await cek(w, 'secim_klasik');
    await w.tap(find.byKey(const ValueKey('arka-pusula')));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    expect(ArkaPlan.secim, ArkaPlanSecimi.pusula);
    for (final t in [TemaSecimi.aydinlik, TemaSecimi.karanlik]) {
      await w.runAsync(() => TemaModu.sec(t));
      await w.pumpAndSettle();
      await cek(w, 'secim_${t.name}');
    }
    final dugme = find.byKey(const ValueKey('arka-indir-pusula'));
    await w.ensureVisible(dugme);
    await w.pumpAndSettle();
    await w.tap(dugme);
    for (var i = 0; i < 10 && gelen.isEmpty; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await w.pump();
    }
    await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await w.pump(const Duration(milliseconds: 500));
    expect(gelen.single.$1, 'Compass Pro');
    expect(gelen.single.$2, File('assets/arka/pusula.jpg').lengthSync());
    expect(find.text('Galeriye kaydedildi: Compass Pro albümü'), findsOneWidget);
    await cek(w, 'indirildi');
    await kapat(w);
  });

  testWidgets('seçim ekranı 20 dilde, dar ekranda ve büyük yazıda taşmaz', (w) async {
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    for (final (boy, olcek) in [(const Size(320, 640), 1.3), (const Size(844, 390), 1.0), (const Size(800, 1280), 1.0)]) {
      w.view.physicalSize = boy;
      for (final d in kDiller) {
        await w.runAsync(() => L.sec(d.kod));
        await w.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: tasarimTemasi(),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(olcek)),
              child: RepaintBoundary(key: const ValueKey('cek'), child: child)),
          home: const ArkaPlanEkrani(),
        ));
        await w.pump(const Duration(seconds: 1));
        expect(w.takeException(), isNull, reason: '${d.kod} $boy');
        if (d.kod == 'de') await cek(w, 'dil_de_${boy.width.toInt()}');
        await w.drag(find.byType(ListView), const Offset(0, -2500));
        await w.pump(const Duration(seconds: 1));
        expect(w.takeException(), isNull, reason: '${d.kod} $boy alt');
      }
    }
  });
}
