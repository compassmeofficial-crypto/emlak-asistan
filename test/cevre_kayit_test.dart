import 'dart:io';

import 'package:emlak_asistan/cevre_analizi.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory k;
  late HttpServer srv;
  var cevaplar = <String, (int, String)>{};
  const eczane = '{"elements":[{"type":"node","lat":37.001,"lon":27.0,"tags":{"amenity":"pharmacy"}}]}';
  String u(String y) => 'http://127.0.0.1:${srv.port}/$y';

  setUp(() async {
    k = await Directory.systemTemp.createTemp('cevre');
    srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) {
      final (kod, metin) = cevaplar[r.uri.path.substring(1)]!;
      r.response
        ..statusCode = kod
        ..write(metin)
        ..close();
    });
    await CevreAnalizi.yukle(klasor: k);
  });
  tearDown(() async {
    await srv.close(force: true);
    await k.delete(recursive: true);
  });

  test('ilk iki sunucu düşerse üçüncüsü; sonuç yeniden açılınca ve sunucular çökünce durur', () async {
    final m = Mulk(id: 1, enlem: 37, boylam: 27);
    cevaplar = {
      'a': (504, 'yogun'),
      'b': (200, '{"elements":[],"remark":"runtime error: Query timed out"}'),
      'c': (200, eczane),
    };
    final r = await CevreAnalizi.analiz(m, sunucular: [u('a'), u('b'), u('c')]);
    expect(r!['eczane']!.sayi, 1);

    await CevreAnalizi.yukle(klasor: k); // uygulama kapanıp açıldı
    expect(CevreAnalizi.sonuc(m)!['eczane']!.sayi, 1);
    expect(CevreAnalizi.sonuc(m)!['eczane']!.enYakin, closeTo(111, 2));

    expect(await CevreAnalizi.analiz(m, sunucular: [u('a'), u('b')]), isNull);
    expect(CevreAnalizi.sonuc(m), isNotNull, reason: 'yenileme başarısızsa eski sonuç kalır');
  });

  test('konum değişirse eski sonuç kullanılmaz; bozuk kayıt dosyası açılışı bozmaz', () async {
    cevaplar = {'c': (200, eczane)};
    await CevreAnalizi.analiz(Mulk(id: 1, enlem: 37, boylam: 27), sunucular: [u('c')]);
    expect(CevreAnalizi.sonuc(Mulk(id: 1, enlem: 38, boylam: 27)), isNull);
    await File('${k.path}/cevre_analizi.json').writeAsString('{bozuk');
    await CevreAnalizi.yukle(klasor: k);
    expect(CevreAnalizi.sonuc(Mulk(id: 1, enlem: 37, boylam: 27)), isNull);
  });
}
