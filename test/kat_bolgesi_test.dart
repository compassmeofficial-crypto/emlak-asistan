// 5. kat manzarası: Bodrum'da hiç, yüksek binalı yerde kendiliğinden, kalan yerde isteyince.
import 'dart:typed_data';

import 'package:emlak_asistan/kat_bolgesi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bilinen yerler', () async {
    final k = await KatBolgesi.yukle();
    for (final (ad, e, b, d) in [
      ('Yalıkavak', 37.1046, 27.2925, KatDurumu.sinirli),
      ('Gümbet', 37.0325, 27.4050, KatDurumu.sinirli),
      ('Bodrum merkez', 37.0353, 27.4300, KatDurumu.sinirli),
      ('Turgutreis', 37.0050, 27.2580, KatDurumu.sinirli),
      ('Datça', 36.7270, 27.6870, KatDurumu.belirsiz),
      ('Kadıköy', 40.9800, 29.0600, KatDurumu.yuksek),
      ('Alanya', 36.5450, 32.0000, KatDurumu.yuksek),
      ('açık deniz', 36.0, 26.0, KatDurumu.belirsiz),
      ('Londra', 51.5, -0.1, KatDurumu.belirsiz),
    ]) {
      expect(k.durum(e, b), d, reason: ad);
    }
  });

  test('veri okunamazsa 5. kat kendiliğinden çıkmaz', () {
    expect(KatBolgesi(Uint8List(0), null).durum(40.98, 29.06), KatDurumu.belirsiz);
  });
}
