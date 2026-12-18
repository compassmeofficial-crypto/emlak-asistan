import 'package:emlak_asistan/valuation.dart';
import 'package:flutter_test/flutter_test.dart';

EmsalVeri comp({
  double price = 5000000,
  double dist = 0,
  int days = 0,
  int? age,
  int? floor,
  int? total,
  bool? elev,
  bool? park,
}) =>
    EmsalVeri(
      areaM2: 100,
      price: price,
      distanceKm: dist,
      ageDays: days,
      buildingAge: age,
      floor: floor,
      totalFloors: total,
      hasElevator: elev,
      hasParking: park,
    );

void main() {
  const subject = SubjectProperty(areaM2: 100);

  test('özdeş emsaller birim fiyatı korur, güven puanı 81', () {
    final comps = List.generate(
        5, (i) => comp(dist: 0.2 * i, days: 10 * i));
    final r = ValuationEngine.compute(subject, comps);
    expect(r.ok, isTrue);
    expect(r.mid, closeTo(5000000, 1));
    expect(r.low, closeTo(5000000, 1));
    expect(r.high, closeTo(5000000, 1));
    expect(r.confidence, 81);
  });

  test('3 emsalden azında değer üretmez', () {
    final r = ValuationEngine.compute(subject, [comp(), comp()]);
    expect(r.ok, isFalse);
    expect(r.explanation.first, contains('En az 3'));
  });

  test('m² girilmezse hata verir', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 0), [comp(), comp(), comp()]);
    expect(r.ok, isFalse);
  });

  test('bina yaşı: 10 yıl eski emsal değeri %3 yukarı taşır', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 100, buildingAge: 0),
        List.generate(3, (_) => comp(age: 10)));
    expect(r.mid, closeTo(5150000, 1));
  });

  test('bina yaşı etkisi en çok %15', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 100, buildingAge: 0),
        List.generate(3, (_) => comp(age: 100)));
    expect(r.mid, closeTo(5750000, 1));
  });

  test('zemin kat mülk, orta kat emsale göre %5 düşük', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 100, floor: 0, totalFloors: 5),
        List.generate(3, (_) => comp(floor: 2, total: 5)));
    expect(r.mid, closeTo(4750000, 1));
  });

  test('asansörsüz 5. kat, asansörlü emsale göre %4 düşük', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(
            areaM2: 100, floor: 5, totalFloors: 8, hasElevator: false),
        List.generate(3, (_) => comp(floor: 5, total: 8, elev: true)));
    expect(r.mid, closeTo(4800000, 1));
  });

  test('otoparklı mülk, otoparksız emsale göre %3 yüksek', () {
    final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 100, hasParking: true),
        List.generate(3, (_) => comp(park: false)));
    expect(r.mid, closeTo(5150000, 1));
  });

  test('fiyatlar dağılınca aralık açılır; alt <= orta <= üst', () {
    final prices = [4.6, 4.8, 4.9, 5.0, 5.0, 5.1, 5.2, 5.4];
    final comps =
        prices.map((p) => comp(price: p * 1e6, dist: 0.3, days: 30)).toList();
    final r = ValuationEngine.compute(subject, comps);
    expect(r.low, closeTo(4800000, 1));
    expect(r.mid, closeTo(5000000, 1));
    expect(r.high, closeTo(5100000, 1));
    expect(r.low <= r.mid && r.mid <= r.high, isTrue);
    expect(r.confidence, 91);
  });

  test('uzak ve eski emsal güveni düşürür ve nedenini açıklar', () {
    final far = List.generate(3, (_) => comp(dist: 3, days: 400));
    final r = ValuationEngine.compute(subject, far);
    expect(r.confidence, lessThan(60));
    expect(r.explanation.join(' '), contains('uzakta'));
    expect(r.explanation.join(' '), contains('eski'));
  });
}
