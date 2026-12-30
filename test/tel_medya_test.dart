// Telefondan gelen fotoğraf ve profil resmi: bilgisayara yazılır ve ekrandaki resimler yenilenir.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/masaustu/tel/eslesme_anahtari.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState s;
  late Map<String, String> qr;

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('tel_medya_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    s = AppState(await Db.open(path: p.join(kok.path, 'pc.db')));
    await s.load();
    await s.setAyar('ad', 'Örnek Danışman');
    await s.setAyar('ofis', 'Örnek Emlak');
    await s.setAyar('telefon', '0555 000 00 00');
    await s.setAyar('yetki_no', '3400001');
    await TelSunucu.ornek.baslat(s);
    qr = {...TelSabit.coz(TelSunucu.ornek.karekod)!};
    // Kayıtlara yalnızca onaylanmış telefon ulaşır.
    qr['k2'] = TelEsitleyici.yeniUuid();
    await TelCihazlar(s).ekle('ornek-telefon', qr['k2']!, '127.0.0.1');
  });

  tearDown(() async {
    await TelSunucu.ornek.durdur();
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<(int, String)> istek(String yontem, String yol, {Object? json, List<int>? ham}) async {
    final c = TelSertifika.istemci(qr['f']!);
    try {
      final r = await c.openUrl(yontem, Uri.parse('https://127.0.0.1:${qr['p']}$yol'));
      r.headers
        ..set('x-tel-anahtar', qr['k2']!)
        ..set('x-tel-yetki', '3400001')
        ..set('x-tel-cihaz', 'ornek-telefon');
      if (json != null) r.add(utf8.encode(jsonEncode(json)));
      if (ham != null) {
        r.contentLength = ham.length;
        r.add(ham);
      }
      final y = await r.close();
      return (y.statusCode, await utf8.decodeStream(y));
    } finally {
      c.close(force: true);
    }
  }

  test('telefondaki fotoğraf ve profil resmi bilgisayara geçer, resimler yenilenir', () async {
    final (kod, govde) = await istek('POST', '/tel/esitle', json: {
      'degisimler': [],
      'medya': ['ornek_ev.jpg', 'profil.jpg'],
      'kisi': 'Örnek Danışman',
      'ofis': 'Örnek Emlak',
      'tel': '0555 000 00 00',
      'profil': {'foto': 'profil.jpg', 'zaman': DateTime.now().millisecondsSinceEpoch},
    });
    expect(kod, 200, reason: govde);
    final eksik = ((jsonDecode(govde) as Map)['eksik'] as List).cast<String>();
    expect(eksik, containsAll(['ornek_ev.jpg', 'profil.jpg']));
    // Profil resmi adı dosyadan önce yazılır: dosya gelince ekran yenilenmeli.
    expect(s.ayar['profil_foto'], 'profil.jpg');

    final once = FotoDeposu.surum.value;
    final bayt = List<int>.generate(5000, (i) => i % 251);
    for (final ad in eksik) {
      final (k, _) = await istek('PUT', '/tel/medya/${Uri.encodeComponent(ad)}', ham: bayt);
      expect(k, 200);
    }
    final klasor = await FotoDeposu.klasor();
    for (final ad in eksik) {
      final f = File(p.join(klasor.path, ad));
      expect(await f.exists(), isTrue, reason: ad);
      expect(await f.readAsBytes(), bayt);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(FotoDeposu.surum.value, greaterThan(once));

    // İkinci eşitlemede eksik kalmaz.
    final (_, g2) = await istek('POST', '/tel/esitle', json: {
      'degisimler': [],
      'medya': ['ornek_ev.jpg', 'profil.jpg'],
      'kisi': 'Örnek Danışman',
      'ofis': 'Örnek Emlak',
      'tel': '0555 000 00 00',
    });
    expect((jsonDecode(g2) as Map)['eksik'], isEmpty);
  });

  test('güvensiz dosya adı reddedilir', () async {
    final (k, _) = await istek('PUT', '/tel/medya/${Uri.encodeComponent('../kotu.jpg')}', ham: [1, 2, 3]);
    expect(k, 400);
  });
}
