import 'dart:io';

import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/db_kur_ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('klasördeki eski veritabanı AppData\'ya kopyalanır, büyük olan seçilir, eskisi kalır', () async {
    final kok = await Directory.systemTemp.createTemp('dbyolu');
    final bos = await Directory(p.join(kok.path, 'yeni_klasor')).create();
    final dolu = await Directory(p.join(kok.path, 'eski_klasor')).create();
    await File(p.join(bos.path, 'emlak.db')).writeAsBytes(List.filled(10, 1));
    await File(p.join(dolu.path, 'emlak.db')).writeAsBytes(List.filled(5000, 2));
    await File(p.join(dolu.path, 'emlak.db-wal')).writeAsBytes(List.filled(7, 3));
    final hedef = p.join(kok.path, 'appdata');

    await masaustuDbYolu(hedefKlasor: hedef, eskiKlasorler: [bos.path, dolu.path]);

    expect(await File(p.join(hedef, 'emlak.db')).length(), 5000);
    expect(await File(p.join(hedef, 'emlak.db-wal')).length(), 7);
    expect(await File(p.join(dolu.path, 'emlak.db')).exists(), isTrue);
    expect(await databaseFactory.getDatabasesPath(), hedef);

    // İkinci açılışta AppData'daki veri korunur, tekrar kopyalanmaz.
    await File(p.join(hedef, 'emlak.db')).writeAsBytes(List.filled(9000, 4));
    await masaustuDbYolu(hedefKlasor: hedef, eskiKlasorler: [dolu.path]);
    expect(await File(p.join(hedef, 'emlak.db')).length(), 9000);
    await kok.delete(recursive: true);
  });

  group('AppData boşken', () {
    late Directory kok;
    late String hedef, eski;
    Future<void> kur(String klasor, String anahtar, int musteri) async {
      await Directory(klasor).create(recursive: true);
      final d = await Db.open(path: p.join(klasor, 'emlak.db'));
      await d.db.insert('ayar', {'anahtar': 'tel_anahtar', 'deger': anahtar});
      for (var i = 0; i < musteri; i++) {
        await d.db.insert('musteri', {'ad': 'Kişi $i'});
      }
      await d.db.close();
    }

    Future<int> say() async {
      final d = await Db.open(path: p.join(hedef, 'emlak.db'));
      final n = (await d.db.query('musteri')).length;
      await d.db.close();
      return n;
    }

    setUp(() async {
      kok = await Directory.systemTemp.createTemp('dbbos');
      hedef = p.join(kok.path, 'appdata');
      eski = p.join(kok.path, 'eski');
    });
    tearDown(() => kok.delete(recursive: true));

    test('eski klasördeki dolu veritabanı yerine geçer, boş olan yedeklenir', () async {
      await kur(hedef, 'yeni', 0);
      await kur(eski, 'eski', 2);
      await masaustuDbYolu(hedefKlasor: hedef, eskiKlasorler: [eski]);
      expect(await say(), 2);
      expect(Directory(hedef).listSync().where((f) => f.path.contains('.bos-')), hasLength(1));
    });

    test('dolu AppData değişmez', () async {
      await kur(hedef, 'yeni', 1);
      await kur(eski, 'eski', 5);
      await masaustuDbYolu(hedefKlasor: hedef, eskiKlasorler: [eski]);
      expect(await say(), 1);
    });

    test('taşınmış verinin hepsini kullanıcı sildiyse geri gelmez', () async {
      await kur(hedef, 'ayni', 0);
      await kur(eski, 'ayni', 3);
      await masaustuDbYolu(hedefKlasor: hedef, eskiKlasorler: [eski]);
      expect(await say(), 0);
    });
  });
}
