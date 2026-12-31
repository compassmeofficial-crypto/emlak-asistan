// Yeni telefon koduyla gerçek program konuşur: fotoğraf, video ve profil resmi iki yönde; değişiklik beklemeden geçer.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'telefon_1_0_17/tel_istemci.dart' as yeni;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bilgisayardaki değişikliği telefon yoklayınca hemen alır; kendi eşitlemesi yeniden uyandırmaz', () async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final kok = await Directory.systemTemp.createTemp('yeni_tel_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => kok.path,
    );
    FotoDeposu.klasoruUnut();
    Future<AppState> ac(String ad) async {
      final s = AppState(await Db.open(path: p.join(kok.path, ad)));
      await s.load();
      for (final e in {'ad': 'Örnek Yönetici', 'ofis': 'Örnek Emlak', 'telefon': '0555 000 00 00', 'yetki_no': '3400001'}.entries) {
        await s.setAyar(e.key, e.value);
      }
      return s;
    }

    final pc = await ac('pc.db'), tel = await ac('tel.db');
    final sun = TelSunucu.ornek, ist = yeni.TelIstemci.ornek;
    await sun.baslat(pc);
    await ist.baslat(tel);
    final (h, _) = await ist.tanis(sun.karekod);
    expect(h, isNull);
    final onay = ist.onayla();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    sun.talep.value!.bilgisayarKarari(true);
    expect(await onay, isNull);
    await ist.esitle();
    await ist.yokla(); // ağ listesi ilk kez okunur
    await ist.esitle();

    // Değişiklik yokken yoklama eşitleme başlatmaz.
    final once = ist.sonEsitleme;
    await ist.yokla();
    await ist.yokla();
    expect(ist.sonEsitleme, once);

    // Bilgisayarda eklenen kayıt, telefonun kendi 30 saniyelik turu beklenmeden gelir.
    await pc.saveMusteri(Musteri(ad: 'Bilgisayarda eklendi'));
    await ist.yokla();
    await tel.load();
    expect(tel.musteriler.map((m) => m.ad), contains('Bilgisayarda eklendi'));

    // Gelen kayıt yeni bir eşitleme zinciri doğurmaz.
    await ist.esitle();
    final son = ist.sonEsitleme;
    await ist.yokla();
    expect(ist.sonEsitleme, son);

    ist.dinlemeyiBirak();
    await sun.durdur();
    await pc.db.db.close();
    await tel.db.db.close();
    await kok.delete(recursive: true);
  });
}
