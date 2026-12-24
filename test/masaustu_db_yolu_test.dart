import 'dart:io';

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
}
