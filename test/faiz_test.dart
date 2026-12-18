import 'dart:io';
import 'dart:math' as math;

import 'package:emlak_asistan/faiz.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('repodaki faiz.json okunur, son değer makul', () {
    final v = FaizVeri.coz(File('assets/data/faiz.json').readAsStringSync());
    expect(v.noktalar, isNotEmpty);
    final son = v.son!;
    expect(son.yillikYuzde, inInclusiveRange(1, 150));
    // Bileşik dönüşüm: 12 ay üst üste bindirince yıllığa dönmeli.
    final geri = (math.pow(1 + son.aylikYaklasik / 100, 12) - 1) * 100;
    expect(geri, closeTo(son.yillikYuzde, 1e-6));
    expect(son.aylikYaklasik, lessThan(son.yillikYuzde / 12));
  });

  test('tarih biçimi ve sıralama', () {
    final v = FaizVeri.coz('{"veri":[["11-12-2026",41.34],["04-12-2026",41.1],["bozuk",1]]}');
    expect(v.noktalar.length, 2);
    expect(v.son!.tarih, DateTime(2026, 12, 11));
    expect(v.son!.yillikYuzde, 41.34);
    expect(v.oncesi(1)!.yillikYuzde, 41.1);
    expect(v.oncesi(5), isNull);
  });
}
