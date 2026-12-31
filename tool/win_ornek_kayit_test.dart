// Derleme makinesinde "daha önce kullanılmış bilgisayar" kurar: KAYIT_YERI klasörüne örnek kayıtlı veritabanı yazar.
// windows.yml, kurulum penceresinde "Güncelle"ye basıp yedeğin gerçekten oluştuğunu bununla dener.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('örnek kayıtlar yazılır', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final kok = Platform.environment['KAYIT_YERI']!;
    await Directory(p.join(kok, 'veritabani')).create(recursive: true);
    final foto = await Directory(p.join(kok, 'mulk_foto')).create(recursive: true);
    await File(p.join(foto.path, 'ornek.jpg')).writeAsBytes(List.filled(200000, 7));
    final s = AppState(await Db.open(path: p.join(kok, 'veritabani', 'emlak.db')));
    await s.load();
    await s.saveMusteri(Musteri(ad: 'Örnek Müşteri'));
    await s.saveMulk(Mulk(baslik: 'Örnek Daire', fiyat: 1));
    await s.setAyar('giris_kullanici', 'yonetici');
    await Giris.sifreKaydet(s, 'sifre123');
    await s.setAyar('ag_mod', 'tek');
    await s.setAyar('son_surum', '36.11.122026');
    expect(s.mulkler, isNotEmpty);
    await s.db.db.close();
  });
}
