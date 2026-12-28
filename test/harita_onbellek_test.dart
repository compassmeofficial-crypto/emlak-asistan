// Harita dosyaları telefonda saklanır: ikinci kez inmez, olmayan dosya sorulmaz, eskiyen yenilenir, yer sınırı aşılmaz.
import 'dart:io';
import 'dart:typed_data';

import 'package:emlak_asistan/harita_onbellek.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer srv;
  late Directory kok;
  var istek = 0, durum = 200, boy = 1000;
  String adres(String ad) => 'http://127.0.0.1:${srv.port}/x/arazi-veri/tr/p/$ad';

  setUp(() async {
    istek = 0;
    durum = 200;
    boy = 1000;
    kok = Directory.systemTemp.createTempSync('harita');
    srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) async {
      istek++;
      r.response.statusCode = durum;
      if (durum == 200) r.response.add(Uint8List(boy)..fillRange(0, boy, istek));
      await r.response.close();
    });
  });
  tearDown(() async {
    await srv.close(force: true);
    kok.deleteSync(recursive: true);
  });
  Future<void> yazilsin() => Future<void>.delayed(const Duration(milliseconds: 150));

  test('ikinci kez ve yeniden açılınca diskten gelir; aynı anda bir kez istenir', () async {
    final o = HaritaOnbellek(klasor: kok);
    final r = await Future.wait([o.indir(adres('0/1/2.gz')), o.indir(adres('0/1/2.gz'))]);
    expect(istek, 1);
    expect(r.map((x) => x.$2!.length), [1000, 1000]);
    await yazilsin();
    durum = 500;
    expect((await HaritaOnbellek(klasor: kok).indir(adres('0/1/2.gz'))).$2, r.first.$2);
    expect(istek, 1);
  });

  test('olmayan dosya bir kez sorulur; sunucu hatası saklanmaz', () async {
    final o = HaritaOnbellek(klasor: kok);
    durum = 500;
    expect((await o.indir(adres('b/1/2.gz'))).$1, 500);
    durum = 404;
    expect(await o.indir(adres('b/1/2.gz')), (404, null));
    await yazilsin();
    expect(await o.indir(adres('b/1/2.gz')), (404, null));
    expect(istek, 2);
  });

  test('süresi dolan yenilenir, inemezse eskisi kullanılır', () async {
    final o = HaritaOnbellek(klasor: kok, omur: Duration.zero);
    await o.indir(adres('a.gz'));
    await yazilsin();
    expect((await o.indir(adres('a.gz'))).$2!.first, 2);
    await yazilsin();
    final a = adres('a.gz');
    await srv.close(force: true);
    expect((await o.indir(a)).$2!.first, 2);
  });

  test('sınır aşılınca en eskiler silinir', () async {
    final o = HaritaOnbellek(klasor: kok, sinir: 5000);
    for (var i = 0; i < 9; i++) {
      await o.indir(adres('$i.gz'));
      await yazilsin();
      final f = File('${kok.path}/p_$i.gz');
      if (f.existsSync()) f.setLastModifiedSync(DateTime.now().subtract(Duration(minutes: 60 - i)));
    }
    final l = [for (final f in kok.listSync().whereType<File>()) f.lengthSync()];
    expect(l.fold(0, (a, b) => a + b), lessThanOrEqualTo(5000));
    expect(File('${kok.path}/p_8.gz').existsSync(), isTrue);
    expect(File('${kok.path}/p_0.gz').existsSync(), isFalse);
  });
}
