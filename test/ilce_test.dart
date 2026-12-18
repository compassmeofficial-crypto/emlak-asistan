import 'dart:io';

import 'package:emlak_asistan/ilce_bul.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final v = IlceVeri.coz(File('assets/data/ilce.json').readAsStringSync());

  test('973 ilçe okunur', () => expect(v.ilceSayisi, 973));

  test('bilinen noktalar doğru ilçeye düşer', () {
    expect(v.bul(39.43, 32.49).metin, 'Haymana, Ankara');
    expect(v.bul(40.99, 29.03).metin, 'Kadıköy, İstanbul');
    expect(v.bul(39.9256, 32.8369).metin, 'Çankaya, Ankara');
    expect(v.bul(37.0344, 27.4305).metin, 'Bodrum, Muğla');
    expect(v.bul(39.58, 32.15).metin, 'Polatlı, Ankara');
  });

  test('denizde ilçe yok, en yakın il yazılır', () {
    final y = v.bul(40.70, 28.00);
    expect(y.ilce, isNull);
    expect(y.il, isNotEmpty);
    expect(y.metin, y.il);
  });

  test('il adları uygulamadaki yazımla aynı (Elazığ, Hakkari)', () {
    expect(v.bul(38.67, 39.22).il, 'Elazığ');
    expect(v.bul(37.58, 43.74).il, 'Hakkari');
  });
}
