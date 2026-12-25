import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/screens/today_screen.dart';
import 'package:emlak_asistan/services/billing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('ana ekranda Pro şeridi: ücretsizde görünür ve satın almayı açar, Pro olunca kalkar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = const Size(400, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      await initializeDateFormatting();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      s = AppState(await Db.open(path: inMemoryDatabasePath));
      await s.load();
      await s.setPro(false);
    });
    final b = BillingService(onProChanged: s.setPro);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<BillingService>.value(value: b),
      ],
      child: const MaterialApp(home: TodayScreen()),
    ));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ProSeridi), findsOneWidget);
    await t.tap(find.text(L.t('profile.pro_ya_gec')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text(L.t('paywall.satin_alimlari_geri_yukle')), findsOneWidget);
    // Aboneliği olmayana "Aboneliği yönet" gösterilmez, olana gösterilir.
    expect(find.text(L.t('paywall.aboneligi_yonet')), findsNothing);
    await t.runAsync(() => s.setPro(true));
    await t.pump(const Duration(seconds: 1));
    expect(find.text(L.t('paywall.aboneligi_yonet')), findsOneWidget);
    expect(find.byType(ProSeridi), findsNothing);
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
