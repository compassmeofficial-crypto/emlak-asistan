// Yayındaki telefon sürümünün kendi koduyla, bilgisayarın ekranda gösterdiği karekodu okutup eşleşme ve eşitleme.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'telefon_1_0_15/tel_istemci.dart' as eski;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('1.0.15 telefonu uygulama içi karekodla eşleşir, kayıtlar iki yöne gider', () async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final kok = await Directory.systemTemp.createTemp('eski_tel_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => kok.path,
    );
    Future<AppState> ac(String ad) async {
      final s = AppState(await Db.open(path: p.join(kok.path, ad)));
      await s.load();
      for (final e in {'ad': 'Örnek Yönetici', 'ofis': 'Örnek Emlak', 'telefon': '0555 000 00 00', 'yetki_no': '3400001'}.entries) {
        await s.setAyar(e.key, e.value);
      }
      return s;
    }

    final pc = await ac('pc.db'), tel = await ac('tel.db');
    final sun = TelSunucu.ornek, ist = eski.TelIstemci.ornek;
    await sun.baslat(pc);
    await ist.baslat(tel);
    await pc.saveMusteri(Musteri(ad: 'Bilgisayardaki'));
    await tel.saveMusteri(Musteri(ad: 'Telefondaki'));

    expect((await ist.tanis(sun.karekod)).$1, 'gecersiz'); // kamera karekodunu bu sürüm tanımaz
    final (h, _) = await ist.tanis(sun.eskiKarekod);
    expect(h, isNull);
    final onay = ist.onayla();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    sun.talep.value!.bilgisayarKarari(true);
    expect(await onay, isNull);
    for (var i = 0; i < 3; i++) {
      await ist.esitle();
    }
    await pc.load();
    await tel.load();
    expect(pc.musteriler.map((m) => m.ad), unorderedEquals(['Bilgisayardaki', 'Telefondaki']));
    expect(tel.musteriler.map((m) => m.ad), unorderedEquals(['Bilgisayardaki', 'Telefondaki']));

    ist.dinlemeyiBirak();
    await sun.durdur();
    await pc.db.db.close();
    await tel.db.db.close();
    await kok.delete(recursive: true);
  });
}
