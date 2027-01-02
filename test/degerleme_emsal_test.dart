import 'dart:io';

import 'package:emlak_asistan/birimfiyat.dart';
import 'package:emlak_asistan/valuation.dart';
import 'package:flutter_test/flutter_test.dart';

EmsalVeri e({double fiyat = 5000000, double km = 0, int gun = 0}) =>
    EmsalVeri(areaM2: 100, price: fiyat, distanceKm: km, ageDays: gun);

void main() {
  const mulk = SubjectProperty(areaM2: 100);
  final veri = BirimFiyatVeri.coz(File('assets/data/birimfiyat.json').readAsStringSync());
  final simdi = DateTime(2027, 1, 2);

  test('40 km ötedeki emsallerle değer üretilmez, nedeni yazar', () {
    final r = ValuationEngine.compute(mulk, List.generate(8, (_) => e(km: 40)));
    expect(r.ok, isFalse);
    expect(r.explanation.first, contains('8 emsal'));
  });

  test('uzak emsal yakınların sonucunu bozmaz', () {
    final r = ValuationEngine.compute(mulk, [for (var i = 0; i < 3; i++) e(), for (var i = 0; i < 9; i++) e(fiyat: 20000000, km: 25)]);
    expect(r.mid, closeTo(5000000, 1));
    expect(r.usedCount, 3);
  });

  test('emsaller uzaklaştıkça güven puanı düşer', () {
    int g(double km) => ValuationEngine.compute(mulk, List.generate(8, (_) => e(km: km))).confidence;
    expect(g(0), 100);
    expect(g(3), lessThanOrEqualTo(60));
    expect(g(9), lessThanOrEqualTo(35));
    expect(g(9), lessThan(g(3)));
  });

  test('bir yıllık emsalin fiyatı ilin resmî verisiyle bugüne taşınır', () {
    final f = bugunePayi(veri, il: 'Muğla', tur: 'daire', islem: 'satilik', simdi: simdi)!;
    final s = veri.seri('bie_birimfiyat', 'Muğla')!;
    final eski = s.veri.firstWhere((x) => x.$1 == '2026-Q1').$2; // 365 gün önce: 2 Ocak 2026
    expect(f(365), closeTo(s.son!.$2 / eski, 1e-9));
    expect(f(365), greaterThan(1));
    expect(f(0), 1);
    final r = ValuationEngine.compute(mulk, List.generate(3, (_) => e(gun: 365)), bugune: f);
    expect(r.mid, closeTo(5000000 * f(365), 1));
    expect(r.explanation.join(), contains('TCMB'));
  });

  test('2 yıldan eski emsal sayılmaz', () {
    expect(ValuationEngine.compute(mulk, List.generate(4, (_) => e(gun: 800))).ok, isFalse);
  });

  test('arsa ve işyerinde konut verisiyle taşıma yapılmaz, kirada kira serisi kullanılır', () {
    expect(bugunePayi(veri, il: 'Muğla', tur: 'arsa', islem: 'satilik', simdi: simdi), isNull);
    expect(bugunePayi(veri, il: 'Muğla', tur: 'isyeri', islem: 'satilik', simdi: simdi), isNull);
    final k = bugunePayi(veri, il: 'Muğla', tur: 'daire', islem: 'kiralik', simdi: simdi)!;
    final s = veri.seri('bie_bk', 'Muğla')!;
    expect(k(365), closeTo(s.son!.$2 / s.veri.firstWhere((x) => x.$1 == '2026-Q1').$2, 1e-9));
  });
}
