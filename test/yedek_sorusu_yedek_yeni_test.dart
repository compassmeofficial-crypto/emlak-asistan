// Açılıştaki yedek sorusu yalnızca kayıt varken ve yedek yok ya da eskiyken çıkar.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/main.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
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
    kok = await Directory.systemTemp.createTemp('duzeltme_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
    await s.setAyar('yedek_bilgi_goruldu', '1');
  });
  tearDown(() async {
    await L.sec('tr');
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> ac(WidgetTester w, Widget ekran) async {
    w.view.physicalSize = const Size(360, 772);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<TelIstemci>.value(value: TelIstemci.ornek),
      ],
      child: MaterialApp(key: UniqueKey(), theme: tasarimTemasi(), home: ekran),
    ));
    await w.pump(const Duration(milliseconds: 500));
  }

  testWidgets('yedek_yeni', (w) async {
    await w.runAsync(() async {
      await s.saveMusteri(Musteri(ad: 'Örnek'));
      await s.setAyar('son_yedek', DateTime.now().toIso8601String());
    });
    await ac(w, const HomeShell());
    await w.pump(const Duration(seconds: 3));
    await w.pump(const Duration(seconds: 1));
    expect(find.text(L.t('yedekuyari.sor_metin')), findsNothing);
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 11));
  });
}
