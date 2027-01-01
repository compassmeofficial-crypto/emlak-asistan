// Karne, deniz manzarası ve endeksler kendi sunucumuzdan gelir. Eksik yayın "burada yok" sanılmaz, internetsizken
// son inen gösterilir, eski sürümün telefonda bıraktıkları karışmaz, uygulama GitHub'a hiç gitmez.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:emlak_asistan/harita_onbellek.dart';
import 'package:emlak_asistan/harita_veri.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
import 'package:emlak_asistan/yer_bilgisi.dart';
import 'package:flutter_test/flutter_test.dart';

const kare = '{"e":["amenity=school"],"n":[[[0],"Örnek Okulu",3703100,2742200]],"k":[]}';

Uint8List paketle(Map<String, List<int>> m) {
  final b = BytesBuilder()..add([67, 80, 49, m.length, 0]);
  for (final e in m.entries) {
    b
      ..addByte(e.key.length)
      ..add(e.key.codeUnits)
      ..add((ByteData(4)..setUint32(0, e.value.length, Endian.little)).buffer.asUint8List());
  }
  m.values.forEach(b.add);
  return b.takeBytes();
}

void main() {
  late HttpServer srv;
  late Directory kok;
  late Map<String, List<int>> dosya;
  final istek = <String>[];
  final asil = HaritaOnbellek.veri;
  HaritaOnbellek yeni() => HaritaOnbellek(paketKok: 'http://127.0.0.1:${srv.port}', klasor: kok, dogrula: true);

  setUp(() async {
    istek.clear();
    HaritaVeri.unut();
    kok = Directory.systemTemp.createTempSync('veri');
    dosya = {
      '/bilgi.json': utf8.encode('{"bolum":{"g":1,"h":1,"v":1}}'),
      '/h/370/274.p': paketle({'740/548': gzip.encode(utf8.encode(kare))}),
    };
    srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) async {
      istek.add(r.uri.path);
      final v = dosya[r.uri.path];
      v == null ? r.response.statusCode = 404 : r.response.add(v);
      await r.response.close();
    });
    HaritaOnbellek.veri = yeni();
  });
  tearDown(() async {
    HaritaOnbellek.veri = asil;
    await srv.close(force: true);
    kok.deleteSync(recursive: true);
  });
  Future<void> yazilsin() => Future<void>.delayed(const Duration(milliseconds: 150));

  test('uygulamada GitHub adresi yok', () {
    final l = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && RegExp(r'github(usercontent)?\.(com|io)').hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(l, isEmpty);
  });

  test('kayıt olan kare okunur, ıssız kare boş döner, aynı paket bir kez iner', () async {
    expect(await HaritaVeri.cevre(37.0344, 27.4305), contains('Örnek Okulu'));
    await HaritaVeri.cevre(37.0345, 27.4306);
    expect(istek, ['/h/370/274.p']);
    expect(await HaritaVeri.cevre(37.06, 27.44), '{"elements":[]}', reason: 'paket var, kare yok');
    expect(await HaritaVeri.cevre(38.5, 33.5), '{"elements":[]}', reason: 'paket yok, bölüm yayında');
  });

  test('bölüm yayında değilse "yok" denmez ve bu cevap saklanmaz', () async {
    final tam = dosya;
    for (final eksik in <Map<String, List<int>>>[
      {}, // adres açılmış, içi boş
      {'/bilgi.json': utf8.encode('{"bolum":{"v":1}}')}, // deniz manzarası ve okullar unutulmuş
      {'/bilgi.json': utf8.encode('<html>')},
    ]) {
      dosya = eksik;
      HaritaOnbellek.veri = yeni();
      expect(await HaritaVeri.cevre(37.0344, 27.4305), isNull);
      expect(await UcVeri().manzaraKare(0, 185, 137), isNull);
      await yazilsin();
    }
    dosya = tam;
    HaritaOnbellek.veri = yeni();
    expect(await HaritaVeri.cevre(37.0344, 27.4305), contains('Örnek Okulu'), reason: 'yayın tamamlanınca düzelir');
    expect(await UcVeri().manzaraKare(0, 185, 137), isEmpty, reason: 'bölüm yayında, bu kare denizi görmüyor');
  });

  test('uygulama yeniden açılınca internetsiz de son inen gösterilir; hiç inmeyen yer bilinmez', () async {
    await HaritaVeri.cevre(37.0344, 27.4305);
    await yazilsin();
    final acilis = yeni();
    await srv.close(force: true);
    HaritaVeri.unut();
    HaritaOnbellek.veri = acilis;
    expect(await HaritaVeri.cevre(37.0344, 27.4305), contains('Örnek Okulu'));
    expect(await HaritaVeri.cevre(39.6, 34.6), isNull);
  });

  test('bozuk paket saklanmaz, düzelince okunur', () async {
    final tam = dosya['/h/370/274.p']!;
    dosya['/h/370/274.p'] = tam.sublist(0, tam.length - 3);
    expect(await HaritaVeri.cevre(37.0344, 27.4305), isNull);
    await yazilsin();
    dosya['/h/370/274.p'] = tam;
    expect(await HaritaVeri.cevre(37.0344, 27.4305), contains('Örnek Okulu'));
  });

  test('eski sürümün "deniz yok" kaydı yeni sürümde okunmaz', () async {
    // 1.0.17 ulaşamadığı ya da bulamadığı dosyayı 30 gün boş saklıyordu.
    File('${kok.path}/tr_p_g_0_185_137.gz').writeAsBytesSync(const []);
    dosya['/g/0/185/137.gz'] = gzip.encode(List.filled(2 * 240 * 240, 9));
    expect((await UcVeri().manzaraKare(0, 185, 137))!.first, 9);
  });

  // VERI_KLASOR=<tool/veri_paket.py çıktısı> VERI_DEPO=<depo>: gerçek paketler eski dosyalarla birebir aynı mı.
  final klasor = Platform.environment['VERI_KLASOR'], depo = Platform.environment['VERI_DEPO'];
  test('gerçek veri: rastgele kareler eskisiyle birebir', () async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((r) async {
      final f = File('$klasor${r.uri.path}');
      f.existsSync() ? r.response.add(f.readAsBytesSync()) : r.response.statusCode = 404;
      await r.response.close();
    });
    final o = HaritaOnbellek(paketKok: 'http://127.0.0.1:${s.port}', klasor: kok, dogrula: true);
    HaritaOnbellek.veri = o;
    final rnd = Random(5);
    final nokta = [(37.0344, 27.4305), (41.0082, 28.9784), (36.8841, 30.7056), (37.1006, 27.2944), (39.9208, 32.8541),
      for (var i = 0; i < 600; i++) (36 + rnd.nextDouble() * 6, 26 + rnd.nextDouble() * 18.7)];
    List<int>? git(String dal, String yol) {
      final r = Process.runSync('git', ['-C', depo!, 'show', 'refs/veri/$dal:$yol'], stdoutEncoding: null);
      return r.exitCode == 0 ? r.stdout as List<int> : null;
    }
    var dolu = 0, bos = 0, deniz = 0;
    for (final (e, b) in nokta) {
      final k = HaritaVeri.kare(e, b);
      final h = git('harita-veri', 'tr/k/$k.json');
      expect(await HaritaVeri.cevre(e, b), HaritaVeri.cevir(h == null ? '{"e":[],"n":[],"k":[]}' : utf8.decode(h), e, b), reason: k);
      final v = git('cevre-veri', 'tr/k/$k.json');
      final (d, g) = await o.al('v/${HaritaVeri.paket(k, 4)}', k);
      expect(g == null ? null : gzip.decode(g), v, reason: k);
      expect(d, v == null ? 404 : 200);
      final m = '0/${(e * 5 + 1e-6).floor()}/${(b * 5 + 1e-6).floor()}.gz';
      final md = git('arazi-veri', 'tr/p/g/$m');
      expect((await o.al('g/$m')).$2, md, reason: m);
      h == null ? bos++ : dolu++;
      if (md != null) deniz++;
    }
    // ignore: avoid_print
    print('karşılaştırılan ${nokta.length}: dolu $dolu, ıssız $bos, deniz manzaralı $deniz');
    final m = await YerBilgisi.getir(37.0344, 27.4305);
    expect(m.mahalle, isNotNull);
    await s.close(force: true);
  }, skip: klasor == null, timeout: const Timeout(Duration(minutes: 5)));
}
