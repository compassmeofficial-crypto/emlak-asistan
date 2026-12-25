// Telefon-bilgisayar bağlantısı: yalnızca karekoddaki bilgisayara, yalnızca şifreli.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  Future<HttpServer> pc(TelSertifika k) async {
    final s = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, k.sunucu());
    s.listen((r) async {
      final g = await utf8.decodeStream(r);
      r.response.write('$g|${r.headers.value('x-tel-anahtar')}');
      await r.response.close();
    });
    return s;
  }

  Future<String> gonder(String iz, int port) async {
    final c = TelSertifika.istemci(iz);
    try {
      final r = await c.openUrl('POST', Uri.parse('https://127.0.0.1:$port/tel/esitle'));
      r.headers.set('x-tel-anahtar', 'GIZLI-ANAHTAR');
      r.write('ORNEK-MUSTERI');
      return await utf8.decodeStream(await r.close());
    } finally {
      c.close(force: true);
    }
  }

  test('üretilen her sertifika çalışır, izleri farklıdır', () async {
    final izler = <String>{};
    for (var i = 0; i < 25; i++) {
      final k = TelSertifika.uret();
      expect(k.iz, hasLength(22));
      izler.add(k.iz);
      final s = await pc(k);
      expect(await gonder(k.iz, s.port), 'ORNEK-MUSTERI|GIZLI-ANAHTAR');
      await s.close(force: true);
    }
    expect(izler, hasLength(25));
  });

  test('kendini bilgisayar gibi gösteren başka cihaza bağlanmaz', () async {
    final asil = TelSertifika.uret(), sahte = TelSertifika.uret();
    final s = await pc(sahte);
    await expectLater(gonder(asil.iz, s.port), throwsA(isA<HandshakeException>()));
    await expectLater(gonder('', s.port), throwsA(isA<HandshakeException>()));
    await s.close(force: true);
  });

  test('aradan dinleyen anahtarı da müşteriyi de göremez', () async {
    final k = TelSertifika.uret();
    final s = await pc(k);
    final dinlenen = <int>[];
    final ara = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    ara.listen((a) async {
      final b = await Socket.connect('127.0.0.1', s.port);
      a.listen((d) { dinlenen.addAll(d); b.add(d); }, onDone: b.destroy, onError: (_) => b.destroy());
      b.listen((d) { dinlenen.addAll(d); a.add(d); }, onDone: a.destroy, onError: (_) => a.destroy());
    });
    expect(await gonder(k.iz, ara.port), 'ORNEK-MUSTERI|GIZLI-ANAHTAR');
    final metin = latin1.decode(dinlenen);
    expect(dinlenen.length, greaterThan(300));
    for (final gizli in ['GIZLI-ANAHTAR', 'ORNEK-MUSTERI', '/tel/esitle']) {
      expect(metin.contains(gizli), isFalse, reason: gizli);
    }
    await ara.close();
    await s.close(force: true);
  });
}
