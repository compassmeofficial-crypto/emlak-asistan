import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('Google yedeği düğmesi açık gelir, kapatılınca Android tarafının okuduğu ayara yazılır', (t) async {
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      await initializeDateFormatting();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      s = AppState(await Db.open(path: inMemoryDatabasePath));
      await s.load();
    });
    await t.pumpWidget(ChangeNotifierProvider<AppState>.value(value: s, child: const MaterialApp(home: ProfileScreen())));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text(L.t('tab.veri')));
    await t.pumpAndSettle();
    final dugme = find.widgetWithText(SwitchListTile, L.t('profile.google_yedek'));
    expect(t.widget<SwitchListTile>(dugme).value, isTrue);
    await t.tap(dugme);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(dugme).value, isFalse);
    final k = (await t.runAsync(() => s.db.all('ayar')))!.firstWhere((x) => x['anahtar'] == 'google_yedek');
    expect(k['deger'], '0');
    expect(s.googleYedek, isFalse);
  });

  test('Android tarafı aynı ayar adını, tabloyu ve dosyayı kullanır', () {
    final j = File('tool/android/YedekAjani.java').readAsStringSync();
    expect(j, contains("SELECT deger FROM ayar WHERE anahtar = 'google_yedek'"));
    expect(j, contains('"emlak.db"'));
    expect(File('lib/db.dart').readAsStringSync(), contains("'emlak.db'"));
    for (final a in ['pro', 'pro_belge', 'pro_gecici']) {
      expect(j, contains("'$a'"));
    }
  });
}
