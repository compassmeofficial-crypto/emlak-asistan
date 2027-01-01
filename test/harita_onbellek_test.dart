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
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:1', klasor: kok);
    final r = await Future.wait([o.indir(adres('0/1/2.gz')), o.indir(adres('0/1/2.gz'))]);
    expect(istek, 1);
    expect(r.map((x) => x.$2!.length), [1000, 1000]);
    await yazilsin();
    durum = 500;
    expect((await HaritaOnbellek(paketKok: 'http://127.0.0.1:1', klasor: kok).indir(adres('0/1/2.gz'))).$2, r.first.$2);
    expect(istek, 1);
  });

  test('olmayan dosya bir kez sorulur; sunucu hatası saklanmaz', () async {
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:1', klasor: kok);
    durum = 500;
    expect((await o.indir(adres('b/1/2.gz'))).$1, 500);
    durum = 404;
    expect(await o.indir(adres('b/1/2.gz')), (404, null));
    await yazilsin();
    expect(await o.indir(adres('b/1/2.gz')), (404, null));
    expect(istek, 2);
  });

  test('süresi dolan yenilenir, inemezse eskisi kullanılır', () async {
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:1', klasor: kok, omur: Duration.zero);
    await o.indir(adres('a.gz'));
    await yazilsin();
    expect((await o.indir(adres('a.gz'))).$2!.first, 2);
    await yazilsin();
    final a = adres('a.gz');
    await srv.close(force: true);
    expect((await o.indir(a)).$2!.first, 2);
  });

  test('sınır aşılınca en eskiler silinir', () async {
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:1', klasor: kok, sinir: 5000);
    for (var i = 0; i < 9; i++) {
      await o.indir(adres('$i.gz'));
      await yazilsin();
      final f = File('${kok.path}/tr_p_$i.gz');
      if (f.existsSync()) f.setLastModifiedSync(DateTime.now().subtract(Duration(minutes: 60 - i)));
    }
    final l = [for (final f in kok.listSync().whereType<File>()) f.lengthSync()];
    expect(l.fold(0, (a, b) => a + b), lessThanOrEqualTo(5000));
    expect(File('${kok.path}/tr_p_8.gz').existsSync(), isTrue);
    expect(File('${kok.path}/tr_p_0.gz').existsSync(), isFalse);
  });

  test('sunucuya konmamış tek dosya asıl yerinden iner', () async {
    // 1.0.16: deniz manzarası sunucuda yoktu, "deniz görünmüyor" sanılıyordu.
    final sunucu = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    sunucu.listen((r) async {
      r.response.statusCode = 404;
      await r.response.close();
    });
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:${sunucu.port}', klasor: kok);
    expect((await o.indir(adres('g/0/185/136.gz'))).$1, 200);
    expect((await o.indir(adres('b/1/2.gz'))).$1, 404); // paketi olan dosyada sunucunun sözü geçer
    await yazilsin();
    await sunucu.close(force: true);
  });

  test('paket yolu: paketleyen betikle aynı bölünür', () {
    expect(HaritaOnbellek.paketYolu('p/b/821/577.gz'), ('b/410/288.p', '821/577'));
    expect(HaritaOnbellek.paketYolu('p/t/799/650.gz'), ('t/199/162.p', '799/650'));
    expect(HaritaOnbellek.paketYolu('p/n/799/650.json.gz'), ('n/99/81.p', '799/650'));
    expect(HaritaOnbellek.paketYolu('p/c/3/40/21.gz'), ('c/3/20/10.p', '40/21'));
    expect(HaritaOnbellek.paketYolu('p/0/199/164.bin.gz'), ('0/99/82.p', '199/164'));
    expect(HaritaOnbellek.paketYolu('p/5/6/5.bin.gz'), ('5/6/5.bin.gz', null));
    expect(HaritaOnbellek.paketYolu('p/ad.json'), ('ad.json', null));
    expect(HaritaOnbellek.paketYolu('k/716/722.bin.gz'), ('k/179/180.p', '716/722'));
  });

  test('komşu dosyalar tek pakette gelir; pakette olmayan 404; paket yeri kapalıysa eski yerden iner', () async {
    var paket = 0, tek = 0, acik = true;
    final s2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => s2.close(force: true));
    s2.listen((r) async {
      final y = r.uri.path;
      if (y.startsWith('/pk/')) {
        paket++;
        if (!acik) {
          r.response.statusCode = 503;
        } else if (y == '/pk/b/410/288.p') {
          final h = BytesBuilder()..add([67, 80, 49, 2, 0]);
          for (final (ad, boy) in [('820/576', 3), ('821/577', 2)]) {
            h..addByte(ad.length)..add(ad.codeUnits)..add([boy, 0, 0, 0]);
          }
          r.response.add((h..add([1, 2, 3, 8, 9])).takeBytes());
        } else {
          r.response.statusCode = 404;
        }
      } else {
        tek++;
        r.response.add([7]);
      }
      await r.response.close();
    });
    final k = 'http://127.0.0.1:${s2.port}', kok2 = '$k/x/arazi-veri/tr/p/b';
    final o = HaritaOnbellek(klasor: kok, paketKok: '$k/pk');
    expect((await o.indir('$kok2/820/576.gz')).$2, [1, 2, 3]);
    expect((await o.indir('$kok2/821/577.gz')).$2, [8, 9]);
    expect(await o.indir('$kok2/820/577.gz'), (404, null));
    expect(await o.indir('$kok2/10/10.gz'), (404, null));
    expect((paket, tek), (2, 0), reason: 'aynı paket bir kez iner');
    acik = false;
    final o2 = HaritaOnbellek(klasor: Directory('${kok.path}/2')..createSync(), paketKok: '$k/pk');
    expect((await o2.indir('$kok2/820/576.gz')).$2, [7]);
    expect((await o2.indir('$kok2/821/577.gz')).$2, [7]);
    expect((paket, tek), (3, 2), reason: 'kapalı yere bir dakika sorulmaz');
  });

  test('boş ya da yarım gelen paket saklanmaz; o an eski yerden, sonra paketten okunur', () async {
    var bozuk = <int>[];
    final s2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => s2.close(force: true));
    final tam = [67, 80, 49, 1, 0, 7, ...'820/576'.codeUnits, 2, 0, 0, 0, 4, 5];
    s2.listen((r) async {
      r.response.add(r.uri.path.startsWith('/pk/') ? bozuk : [7]);
      await r.response.close();
    });
    final k = 'http://127.0.0.1:${s2.port}', a = '$k/x/arazi-veri/tr/p/b/820/576.gz';
    for (final b in [<int>[], tam.sublist(0, tam.length - 1)]) {
      bozuk = b;
      expect((await HaritaOnbellek(klasor: kok, paketKok: '$k/pk').indir(a)).$2, [7]);
      await yazilsin();
    }
    bozuk = tam;
    expect((await HaritaOnbellek(klasor: kok, paketKok: '$k/pk').indir(a)).$2, [4, 5]);
  });

  test('bilgisayarda bütün harita sığar, telefonda yer sınırlıdır', () {
    expect(HaritaOnbellek.haritaSiniri(true), greaterThan(700 * 1000 * 1000));
    expect(HaritaOnbellek.veriSiniri(true), greaterThan(180 * 1000 * 1000));
    expect(HaritaOnbellek.haritaSiniri(false), 100 * 1024 * 1024);
    expect(HaritaOnbellek.veriSiniri(false), 40 * 1024 * 1024);
  });
}
