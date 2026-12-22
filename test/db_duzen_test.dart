// Veritabanı düzeni: indeksler her açılışta oluşur, silme işlemleri bağlı kayıtları birlikte temizler.
import 'dart:io';

import 'package:emlak_asistan/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Set<String>> _indeksAdlari(Db db) async => {
      for (final r in await db.db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'"))
        r['name'] as String
    };

void main() {
  late Directory gecici;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    gecici = await Directory.systemTemp.createTemp('db_duzen_');
  });

  tearDown(() async {
    if (await gecici.exists()) await gecici.delete(recursive: true);
  });

  test('indeksler ilk kurulumda oluşur ve yeniden açılışta hata vermez', () async {
    final yol = '${gecici.path}/a.db';
    var db = await Db.open(path: yol);
    expect(await _indeksAdlari(db), containsAll(Db.indeksler.keys));
    await db.db.close();
    db = await Db.open(path: yol);
    expect(await _indeksAdlari(db), containsAll(Db.indeksler.keys));
    expect(await db.db.getVersion(), 11);
    await db.db.close();
  });

  test('indeks silinirse bir sonraki açılışta geri gelir', () async {
    final yol = '${gecici.path}/b.db';
    var db = await Db.open(path: yol);
    await db.db.execute('DROP INDEX idx_mulk_durum');
    await db.db.close();
    db = await Db.open(path: yol);
    expect(await _indeksAdlari(db), contains('idx_mulk_durum'));
    await db.db.close();
  });

  test('mulkuSil mülkü ve bağlı kayıtları siler, randevuyu korur', () async {
    final db = await Db.open(path: '${gecici.path}/c.db');
    final a = await db.insert('mulk', {'baslik': 'A'});
    final b = await db.insert('mulk', {'baslik': 'B'});
    for (final t in ['degerleme', 'emsal', 'hatirlatici', 'aktivite']) {
      await db.insert(t, {'mulk_id': a});
      await db.insert(t, {'mulk_id': b});
    }
    await db.insert('randevu', {'baslangic': '2026-12-20T10:00:00', 'mulk_id': a});

    await db.mulkuSil(a);

    expect(await db.all('mulk'), hasLength(1));
    for (final t in ['degerleme', 'emsal', 'hatirlatici', 'aktivite']) {
      final kalan = await db.all(t);
      expect(kalan, hasLength(1), reason: t);
      expect(kalan.single['mulk_id'], b, reason: t);
    }
    final randevu = (await db.all('randevu')).single;
    expect(randevu['mulk_id'], isNull);
    await db.db.close();
  });

  test('musteriyiSil müşteriyi ve bağlı kayıtları siler, mülk ve randevuyu korur', () async {
    final db = await Db.open(path: '${gecici.path}/d.db');
    final m1 = await db.insert('musteri', {'ad': 'Ayşe'});
    final m2 = await db.insert('musteri', {'ad': 'Can'});
    for (final t in ['talep', 'aktivite', 'hatirlatici']) {
      await db.insert(t, {'musteri_id': m1});
      await db.insert(t, {'musteri_id': m2});
    }
    final mulk = await db.insert('mulk', {'baslik': 'X', 'sahip_musteri_id': m1});
    await db.insert('randevu', {'baslangic': '2026-12-20T10:00:00', 'musteri_id': m1});

    await db.musteriyiSil(m1);

    expect(await db.all('musteri'), hasLength(1));
    for (final t in ['talep', 'aktivite', 'hatirlatici']) {
      final kalan = await db.all(t);
      expect(kalan, hasLength(1), reason: t);
      expect(kalan.single['musteri_id'], m2, reason: t);
    }
    final x = (await db.all('mulk', where: 'id = ?', args: [mulk])).single;
    expect(x['sahip_musteri_id'], isNull);
    expect((await db.all('randevu')).single['musteri_id'], isNull);
    await db.db.close();
  });

  test('silme işlemi yarıda hata verirse hiçbir kayıt silinmez', () async {
    final db = await Db.open(path: '${gecici.path}/e.db');
    final id = await db.insert('mulk', {'baslik': 'A'});
    await db.insert('degerleme', {'mulk_id': id});
    await db.db.execute('DROP TABLE aktivite'); // işlemin ortasında hata çıkarır
    await expectLater(db.mulkuSil(id), throwsA(anything));
    expect(await db.all('mulk'), hasLength(1));
    expect(await db.all('degerleme'), hasLength(1));
    await db.db.close();
  });
}
