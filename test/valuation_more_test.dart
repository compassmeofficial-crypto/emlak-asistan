import 'package:emlak_asistan/valuation.dart';
import 'package:flutter_test/flutter_test.dart';

EmsalVeri comp({
  double area = 100,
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
      areaM2: area,
      price: price,
      distanceKm: dist,
      ageDays: days,
      buildingAge: age,
      floor: floor,
      totalFloors: total,
      hasElevator: elev,
      hasParking: park,
    );

List<EmsalVeri> same(int n, EmsalVeri Function() f) =>
    List.generate(n, (_) => f());

void main() {
  const subject = SubjectProperty(areaM2: 100);

  group('ağırlıklı yüzdelik', () {
    test('eşit ağırlıkta medyan', () {
      expect(
          ValuationEngine.weightedQuantile([1, 2, 3, 4], [1, 1, 1, 1], 0.5), 2);
    });

    test('ağır ağırlıklı değer sonuca hakim olur', () {
      expect(ValuationEngine.weightedQuantile([1, 2, 3], [1, 1, 10], 0.5), 3);
    });

    test('girdi sırası sonucu değiştirmez', () {
      expect(ValuationEngine.weightedQuantile([3, 1, 2], [1, 1, 1], 0.5), 2);
    });

    test('q=1 en büyüğü, q=0 en küçüğü verir', () {
      expect(ValuationEngine.weightedQuantile([1, 2, 3], [1, 1, 1], 1.0), 3);
      expect(ValuationEngine.weightedQuantile([5, 1, 9], [1, 1, 1], 0.0), 1);
    });
  });

  group('düzeltme katsayıları', () {
    test('yaş bilinmiyorsa düzeltme yok', () {
      expect(ValuationEngine.ageFactor(null, 5), 1.0);
      expect(ValuationEngine.ageFactor(5, null), 1.0);
    });

    test('daha yeni emsal değeri aşağı taşır (10 yıl = 0,97)', () {
      expect(ValuationEngine.ageFactor(0, 10), closeTo(0.97, 1e-12));
    });

    test('kat etkileri: zemin -5%, üst kat -2%, orta kat 0', () {
      expect(ValuationEngine.floorEffect(0, 5), -0.05);
      expect(ValuationEngine.floorEffect(-1, 5), -0.05);
      expect(ValuationEngine.floorEffect(5, 5), -0.02);
      expect(ValuationEngine.floorEffect(2, 5), 0);
      expect(ValuationEngine.floorEffect(null, 5), 0);
      expect(ValuationEngine.floorEffect(1, 1), 0);
    });

    test('asansör etkisi yalnızca asansörsüz 4. kat ve üstünde', () {
      expect(ValuationEngine.elevatorEffect(4, false), -0.04);
      expect(ValuationEngine.elevatorEffect(3, false), 0);
      expect(ValuationEngine.elevatorEffect(8, true), 0);
      expect(ValuationEngine.elevatorEffect(8, null), 0);
      expect(ValuationEngine.elevatorEffect(null, false), 0);
    });
  });

  group('hesaplama', () {
    test('yakın emsal baskınsa aralık o değere çöker, güven 40', () {
      final comps = [
        comp(price: 4000000, dist: 4),
        comp(price: 5000000),
        comp(price: 6000000, dist: 4),
      ];
      final r = ValuationEngine.compute(subject, comps);
      expect(r.low, closeTo(5000000, 1));
      expect(r.mid, closeTo(5000000, 1));
      expect(r.high, closeTo(5000000, 1));
      expect(r.confidence, 40);
    });

    test('eşit ağırlıkta 4-5-6 milyon: aralık 4 / 5 / 6, güven 55', () {
      final comps = [
        comp(price: 4000000),
        comp(price: 5000000),
        comp(price: 6000000),
      ];
      final r = ValuationEngine.compute(subject, comps);
      expect(r.low, closeTo(4000000, 1));
      expect(r.mid, closeTo(5000000, 1));
      expect(r.high, closeTo(6000000, 1));
      expect(r.confidence, 55);
    });

    test('eski emsalin ağırlığı düşer: yüksek uç 5 milyona iner', () {
      final comps = [
        comp(price: 4000000),
        comp(price: 5000000),
        comp(price: 6000000, days: 360),
      ];
      final r = ValuationEngine.compute(subject, comps);
      expect(r.low, closeTo(4000000, 1));
      expect(r.mid, closeTo(5000000, 1));
      expect(r.high, closeTo(5000000, 1));
      expect(r.confidence, 55);
    });

    test('geçersiz emsaller (alan veya fiyat 0) sayılmaz', () {
      final comps = [
        comp(),
        comp(),
        comp(),
        comp(area: 0),
        comp(price: 0),
      ];
      final r = ValuationEngine.compute(subject, comps);
      expect(r.ok, isTrue);
      expect(r.usedCount, 3);
      expect(r.confidence, 75);
    });

    test('geçerli emsal 3\'ün altına düşerse hata verir', () {
      final r = ValuationEngine.compute(
          subject, [comp(), comp(), comp(area: 0)]);
      expect(r.ok, isFalse);
      expect(r.explanation.first, contains('şu an 2'));
    });

    test('daha yeni emsal, 10 yaşındaki mülkü %3 aşağı çeker', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(areaM2: 100, buildingAge: 10),
          same(3, () => comp(age: 0)));
      expect(r.mid, closeTo(4850000, 1));
    });

    test('üst kat mülk, orta kat emsale göre %2 düşük', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(areaM2: 100, floor: 5, totalFloors: 5),
          same(3, () => comp(floor: 2, total: 5)));
      expect(r.mid, closeTo(4900000, 1));
    });

    test('3. kat asansörsüz mülk düzeltme almaz', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(
              areaM2: 100, floor: 3, totalFloors: 6, hasElevator: false),
          same(3, () => comp(floor: 3, total: 6, elev: true)));
      expect(r.mid, closeTo(5000000, 1));
    });

    test('asansörlü mülk, asansörsüz 6. kat emsale göre 1/0,96 katı', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(
              areaM2: 100, floor: 6, totalFloors: 9, hasElevator: true),
          same(3, () => comp(floor: 6, total: 9, elev: false)));
      expect(r.mid, closeTo(5208333.33, 0.01));
    });

    test('değer mülkün m²\'si ile ölçeklenir (150 m² = 7,5 milyon)', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(areaM2: 150), same(3, () => comp()));
      expect(r.mid, closeTo(7500000, 1));
    });

    test('yaş ve otopark düzeltmeleri çarpılır (1,03 × 1,03)', () {
      final r = ValuationEngine.compute(
          const SubjectProperty(areaM2: 100, buildingAge: 0, hasParking: true),
          same(3, () => comp(age: 10, park: false)));
      expect(r.mid, closeTo(5304500, 1));
    });

    test('farklı alanlı emsaller birim fiyat üzerinden karşılaştırılır', () {
      // 50 m² x 2,5 milyon ve 200 m² x 10 milyon de 50.000 ₺/m².
      final r = ValuationEngine.compute(subject, [
        comp(area: 50, price: 2500000),
        comp(area: 200, price: 10000000),
        comp(),
      ]);
      expect(r.mid, closeTo(5000000, 1));
    });
  });

  group('güven puanı', () {
    test('8 özdeş, aynı noktadaki, bugünkü emsal: 100', () {
      final r = ValuationEngine.compute(subject, same(8, () => comp()));
      expect(r.confidence, 100);
    });

    test('3 özdeş emsal: 75', () {
      final r = ValuationEngine.compute(subject, same(3, () => comp()));
      expect(r.confidence, 75);
    });

    test('dağınık, uzak ve eski 3 emsal: 15', () {
      final r = ValuationEngine.compute(subject, [
        comp(price: 2000000, dist: 5, days: 500),
        comp(price: 5000000, dist: 5, days: 500),
        comp(price: 9000000, dist: 5, days: 500),
      ]);
      expect(r.confidence, 15);
    });

    test('puan her zaman 0-100 arasındadır', () {
      for (final n in [3, 5, 8, 12]) {
        for (final d in [0.0, 1.0, 10.0]) {
          final r = ValuationEngine.compute(
              subject,
              List.generate(
                  n, (i) => comp(price: 4000000.0 + i * 300000, dist: d, days: i * 90)));
          expect(r.confidence, inInclusiveRange(0, 100));
          expect(r.low <= r.mid && r.mid <= r.high, isTrue);
        }
      }
    });
  });

  group('açıklama notları', () {
    test('5\'ten az emsalde uyarı, 8 emsalde yok', () {
      final az = ValuationEngine.compute(subject, same(3, () => comp()));
      expect(az.explanation.join(' '), contains('Emsal sayısı az'));
      final cok = ValuationEngine.compute(subject, same(8, () => comp()));
      expect(cok.explanation.join(' '), isNot(contains('Emsal sayısı az')));
    });

    test('değişim katsayısı %16 olunca dağınıklık notu çıkar', () {
      final r = ValuationEngine.compute(subject, [
        comp(price: 4000000),
        comp(price: 5000000),
        comp(price: 6000000),
      ]);
      expect(r.explanation.join(' '), contains('%16'));
    });

    test('özdeş emsalde dağınıklık, uzaklık ve eskilik notu yok', () {
      final r = ValuationEngine.compute(subject, same(8, () => comp()));
      final text = r.explanation.join(' ');
      expect(text, isNot(contains('uzak')));
      expect(text, isNot(contains('eski')));
      expect(text, isNot(contains('değişim katsayısı')));
    });
  });
}
