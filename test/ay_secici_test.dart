// Ajandada ay ve yıl başlığına dokununca açılan menü.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/plan_screen.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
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
    kok = await Directory.systemTemp.createTemp('ay_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
  });
  tearDown(() async {
    await L.sec('tr');
    Renk.koyu = false;
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> ac(WidgetTester w, {Size boyut = const Size(360, 760), double yazi = 1}) async {
    w.view.physicalSize = boyut;
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: s,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: tasarimTemasi(koyu: Renk.koyu),
        locale: L.locale,
        supportedLocales: [for (final d in kDiller) Locale(d.kod)],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi)), child: w!),
        home: const PlanScreen(),
      ),
    ));
    await w.pump(const Duration(milliseconds: 400));
  }

  String ayAdi(DateTime d) {
    final t = DateFormat('LLLL', L.intlYerel).format(d);
    return t[0].toUpperCase() + t.substring(1);
  }

  String baslik(DateTime d) {
    final t = DateFormat('MMMM y', L.intlYerel).format(d);
    return t[0].toUpperCase() + t.substring(1);
  }

  Future<void> menu(WidgetTester w) async {
    await w.tap(find.byIcon(Icons.arrow_drop_down_rounded));
    await w.pumpAndSettle();
  }

  Finder icinde(Finder f) => find.descendant(of: find.byType(TextButton), matching: f);

  testWidgets('ileri bir yılın ayı seçilir, o ayın randevusu görünür; bu ay seçilince bugüne döner', (w) async {
    final simdi = DateTime.now(), hedef = DateTime(simdi.year + 1, 3, 1, 14);
    await w.runAsync(() => s.saveRandevu(Randevu(baslik: 'Uzak randevu', baslangic: hedef)));
    await ac(w);
    expect(find.text(baslik(simdi)), findsOneWidget);
    await menu(w);
    await w.tap(find.byTooltip('Sonraki sayfa'));
    await w.pumpAndSettle();
    await w.tap(icinde(find.text(ayAdi(hedef))));
    await w.pumpAndSettle();
    expect(find.text(baslik(hedef)), findsOneWidget);
    expect(find.text('Uzak randevu'), findsOneWidget);

    // Yıl, menü yeniden açılınca seçili günün yılından başlar.
    await menu(w);
    expect(find.text('${hedef.year}'), findsOneWidget);
    await w.tap(find.byTooltip('Önceki sayfa'));
    await w.pumpAndSettle();
    await w.tap(icinde(find.text(ayAdi(simdi))));
    await w.pumpAndSettle();
    expect(find.text(baslik(simdi)), findsOneWidget);
    expect(find.text(L.t('plan.bugun')), findsNothing); // bugün seçili
  });

  testWidgets('seçilen ayda açılan yeni randevu formu o ayın tarihini taşır', (w) async {
    final hedef = DateTime(DateTime.now().year + 1, 5);
    await ac(w);
    await menu(w);
    await w.tap(find.byTooltip('Sonraki sayfa'));
    await w.pumpAndSettle();
    await w.tap(icinde(find.text(ayAdi(hedef))));
    await w.pumpAndSettle();
    await w.tap(find.byType(FloatingActionButton));
    await w.pumpAndSettle();
    expect(find.text(DateFormat('d MMM y', L.intlYerel).format(hedef)), findsOneWidget);
  });

  testWidgets('20 dilde, dar ekranda ve büyük yazıda taşmaz', (w) async {
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await ac(w, boyut: const Size(320, 1100), yazi: 1.3);
      await menu(w);
      expect(w.takeException(), isNull, reason: d.kod);
      expect(icinde(find.text(ayAdi(DateTime(2026, 9)))), findsOneWidget, reason: d.kod);
      final sag = w.getRect(icinde(find.text(ayAdi(DateTime(2026, 12)))));
      expect(sag.left >= 0 && sag.right <= 320, isTrue, reason: d.kod);
    }
  });
}
