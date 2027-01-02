// Değerleme ekranı: 5 mülk yoksa düğme kapalı ve nedeni yazar; varsa fiyat, hangi bölgeye dayandığıyla birlikte çıkar.
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:emlak_asistan/screens/valuation_screen.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState s;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting();
    for (final (ad, dosyalar) in [
      (Yazi.sans, ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']),
      (Yazi.serif, ['DejaVuSerif.ttf', 'DejaVuSerif-Bold.ttf']),
    ]) {
      final y = FontLoader(ad);
      for (final d in dosyalar) {
        y.addFont(rootBundle.load('assets/fonts/$d'));
      }
      await y.load();
    }
    if (Platform.environment['IC'] case final yol?) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(yol).readAsBytesSync())))).load();
    }
    kok = await Directory.systemTemp.createTemp('degerleme_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
  });
  tearDown(() async {
    await L.sec('tr');
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> ekle(int n) async {
    for (var i = 0; i < n; i++) {
      await s.saveMulk(Mulk(
          baslik: 'Örnek daire ${i + 1}', il: 'Muğla', ilce: 'Bodrum', mahalle: 'Yalıkavak', m2: 90 + i * 8, oda: 2, kat: i % 3, toplamKat: 3,
          binaYasi: 4 + i * 3, asansor: true, fiyat: 15000000 + i * 900000, durum: i == 1 ? 'satildi' : 'aktif',
          kapanisFiyat: i == 1 ? 15200000 : null, kapanisTarih: i == 1 ? DateTime.now() : null)
        ..manzara = i.isEven ? 'deniz' : 'yok');
    }
  }

  Future<void> ac(WidgetTester w, Widget ekran) async {
    w.view.physicalSize = const Size(390, 1350);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(RepaintBoundary(
      key: const Key('resim'),
      child: ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: tasarimTemasi(), home: KeyedSubtree(key: UniqueKey(), child: ekran)),
      ),
    ));
    await w.pump(const Duration(milliseconds: 600));
  }

  Future<void> cek(WidgetTester w, String ad) async {
    final yol = Platform.environment['CEK'];
    if (yol == null) return;
    await w.runAsync(() async {
      final r = await (w.renderObject(find.byKey(const Key('resim'))) as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$yol/$ad.png').writeAsBytesSync((await r.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  Finder dugme() => find.ancestor(of: find.text(L.t('valuation.degeri_hesapla')), matching: find.byWidgetPredicate((x) => x is FilledButton));

  testWidgets('3 mülkle düğme kapalı, kaç mülk eksik olduğu yazar', (w) async {
    await w.runAsync(() => ekle(4));
    await ac(w, ValuationScreen(mulk: s.mulkler.first));
    expect(w.widget<FilledButton>(dugme()).onPressed, isNull);
    expect(find.textContaining('en az 5 mülkünüz olmalı. Şu an: 3.'), findsOneWidget);
    await cek(w, 'eksik');
  });

  testWidgets('bölgede 5 mülk varsa fiyat ve dayanağı görünür, kayıt geçmişe düşer', (w) async {
    await w.runAsync(() => ekle(7));
    final m = s.mulkler.first;
    await ac(w, ValuationScreen(mulk: m));
    expect(w.widget<FilledButton>(dugme()).onPressed, isNotNull);
    await w.tap(dugme());
    for (var i = 0; i < 20 && find.text(L.t('valuation.deger_araligi')).evaluate().isEmpty; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await w.pump();
    }
    expect(find.textContaining('Yalıkavak, Bodrum bölgesindeki 6 mülkünüz baz alınarak değerleme yapılmıştır.'), findsOneWidget);
    await cek(w, 'sonuc');
    final l = await w.runAsync(() => s.degerlemelerOf(m.id!));
    expect(l, hasLength(1));
  });

  testWidgets('hızlı değerleme: bölge seçilir; 20 dilde taşma yok', (w) async {
    await ac(w, const ValuationScreen());
    expect(find.textContaining('önce aynı mahallede'), findsOneWidget);
    await w.runAsync(() => ekle(6));
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await ac(w, const ValuationScreen());
      await w.tap(find.byType(DropdownButtonFormField<String>));
      await w.pump(const Duration(milliseconds: 400));
      await w.tap(find.textContaining('(6)').last);
      await w.pump(const Duration(milliseconds: 400));
      expect(w.takeException(), isNull, reason: d.kod);
      expect(w.widget<FilledButton>(dugme()).onPressed, isNotNull, reason: d.kod);
      await cek(w, 'hizli-${d.kod}');
    }
  });

  testWidgets('mülk formunda manzara seçilir, notlarda işaret görünmez', (w) async {
    await w.runAsync(() => ekle(1));
    final m = s.mulkler.first..notlar = '${s.mulkler.first.notlar}\nAidat 2.000';
    await ac(w, MulkFormScreen(mulk: m));
    await w.scrollUntilVisible(find.text(L.t('manzara.baslik')), 300, scrollable: find.byType(Scrollable).first);
    await w.pump();
    expect(w.widget<ChoiceChip>(find.ancestor(of: find.text(L.t('manzara.deniz')), matching: find.byType(ChoiceChip))).selected, isTrue);
    await cek(w, 'form');
    expect(find.textContaining('≋'), findsNothing);
  });
}
