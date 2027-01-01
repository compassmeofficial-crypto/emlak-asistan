// Eşleştir sayfası: bilgisayar bu telefonu tanımıyorsa "bilgisayar kapalı" demez, karekodu yeniden taratmayı ister.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/tel/eslestir_ekrani.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('eşleşme durumları doğru yazıyla görünür', (t) async {
    final t2 = TelIstemci.ornek;
    final (s, kok) = (await t.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final kok = await Directory.systemTemp.createTemp('durum_');
      final s = AppState(await Db.open(path: p.join(kok.path, 't.db')));
      await s.load();
      await t2.baslat(s);
      t2.dinlemeyiBirak();
      for (final e in {'tel_pc_anahtar': 'a' * 32, 'tel_pc_iz': 'i' * 22, 'tel_pc_ad': 'ORNEK-PC'}.entries) {
        await s.setAyar(e.key, e.value);
      }
      return (s, kok);
    }))!;
    Future<void> ac(String durum) async {
      t2.durum = durum;
      await t.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: t2)],
        child: MaterialApp(home: EslestirEkrani(key: UniqueKey())),
      ));
      await t.pump();
    }

    await ac('taninmiyor');
    expect(find.text(L.t('tel.yenile_baslik')), findsOneWidget);
    expect(find.text(L.t('tel.taninmiyor')), findsOneWidget);
    expect(find.text(L.t('tel.tekrar_tarat')), findsOneWidget);

    await ac('cevrimdisi');
    expect(find.text('ORNEK-PC'), findsOneWidget);
    expect(find.text(L.t('tel.bekliyor', {'n': 0})), findsOneWidget);

    // Bilgiler tutmuyorsa "Tamam"dan sonra "bilgisayar kapalı" denmez.
    await ac('yetkisiz');
    await t.tap(find.text(L.t('tel.tamam')));
    await t.pump();
    expect(find.text('ORNEK-PC'), findsOneWidget);
    expect(find.text(L.t('tel.yetkisiz')), findsOneWidget);
    expect(find.text(L.t('tel.bekliyor', {'n': 0})), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await s.db.db.close();
      await kok.delete(recursive: true);
    });
  });
}
