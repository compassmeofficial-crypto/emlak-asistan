import 'dart:io';

import 'package:emlak_asistan/masaustu/asistan/ilan_cek.dart';
import 'package:emlak_asistan/masaustu/asistan/web_motor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Yalnızca gerçek Mac'te (mac.yml): program içi tarayıcı sayfayı açar, ilanı okur, belgeyi indirir.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sayfa açılır, ilan okunur, geri gidilir, belge iner', (t) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((r) {
      if (r.uri.path.endsWith('.pdf')) {
        r.response.add([37, 80, 68, 70]);
      } else {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<title>Deneme ${r.uri.path}</title><h1>Yalıkavak villa</h1><p>İlan no: 1234567</p><p>5.000.000 TL 120 m² 3+1</p>');
      }
      r.response.close();
    });
    final kok = 'http://127.0.0.1:${s.port}';
    final m = WebMotor();
    await m.baslat();
    expect(m.acik, isTrue);
    final basliklar = <String>[], inen = <String>[];
    var yuk = true, geri = false;
    m.baslik.listen(basliklar.add);
    m.indirilen.listen(inen.add);
    m.yukleniyor.listen((v) => yuk = v);
    m.gecmis.listen((g) => geri = g.geri);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: m.gorunum())));

    Future<void> bekle(bool Function() tamam, String ne) async {
      for (var i = 0; i < 100 && !tamam(); i++) {
        await t.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(tamam(), isTrue, reason: ne);
    }

    await m.git('$kok/bir');
    await bekle(() => !yuk && basliklar.contains('Deneme /bir'), 'ilk sayfa');
    final j = await m.betik(ilanSayfaBetigi);
    expect(j, isA<Map<String, dynamic>>());
    expect('${(j! as Map)['metin']}', contains('Yalıkavak villa'));
    expect(ilanAktarimi(j as Map<String, dynamic>), isNotNull);
    expect('${await m.betik('document.body ? document.body.innerText : ""')}', contains('5.000.000 TL'));

    await m.git('$kok/iki');
    await bekle(() => basliklar.contains('Deneme /iki') && geri, 'ikinci sayfa ve geri düğmesi');
    await m.git('$kok/Tapu%20Belgesi.pdf');
    await bekle(() => inen.isNotEmpty, 'belge');
    expect(inen.first, endsWith('Tapu Belgesi.pdf'));
    expect(await File(inen.first).length(), 4);
    await t.pumpWidget(const SizedBox());
    await m.kapat();
    await s.close(force: true);
  });
}
