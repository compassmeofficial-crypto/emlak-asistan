// Bilgisayar fotoğrafı yazamazsa telefon "gönderildi" demez; eşitleme hatası günlüğe düşer.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/gunluk.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PUT 500 günlüğe hata, 200 gönderildi yazar; bozuk cevap sessiz kalmaz', () async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final kok = await Directory.systemTemp.createTemp('tel_hata_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    const anahtar = '0123456789abcdef0123';
    final kimlik = TelSertifika.uret();
    var putKodu = 500;
    var bozuk = false;
    final pc = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, kimlik.sunucu());
    pc.listen((r) async {
      await r.drain<void>();
      Object cevap = const {};
      if (r.uri.path == '/tel/durum') cevap = {'ozet': TelSabit.anahtarOzeti(anahtar)};
      if (r.uri.path == '/tel/esitle') {
        cevap = bozuk ? {'degisimler': 'liste değil'} : {'degisimler': [], 'eksik': ['ev.jpg']};
      }
      if (r.method == 'PUT') r.response.statusCode = putKodu;
      r.response.write(jsonEncode(cevap));
      await r.response.close();
    });

    final foto = File(p.join(kok.path, 'mulk_foto', 'ev.jpg'));
    await foto.create(recursive: true);
    await foto.writeAsBytes(List.filled(2000, 7));
    final s = AppState(await Db.open(path: p.join(kok.path, 'tel.db')));
    await s.load();
    for (final e in {
      'yetki_no': '3400001',
      'tel_pc_anahtar': anahtar,
      'tel_pc_iz': kimlik.iz,
      'tel_pc_adres': '127.0.0.1:${pc.port}',
    }.entries) {
      await s.setAyar(e.key, e.value);
    }
    final t = TelIstemci.ornek;
    await t.baslat(s);
    await t.esitle();
    var g = await Gunluk.metin();
    expect(g, contains('PUT medya ev.jpg HATA 500'));
    expect(g, isNot(contains('ev.jpg gönderildi')));

    putKodu = 200;
    await t.esitle();
    g = await Gunluk.metin();
    expect(g, contains('PUT medya ev.jpg gönderildi'));

    bozuk = true;
    await t.esitle();
    expect(await Gunluk.metin(), contains('EŞİTLEME HATA'));

    t.dinlemeyiBirak();
    await pc.close(force: true);
    await s.db.db.close();
    await kok.delete(recursive: true);
  });
}
