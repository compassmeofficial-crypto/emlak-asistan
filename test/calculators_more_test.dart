import 'package:emlak_asistan/calculators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('komisyon', () {
    test('tek taraf, varsayılan %20 KDV', () {
      final r = Calc.commission(5000000, 2);
      expect(r.net, closeTo(100000, 0.01));
      expect(r.kdv, closeTo(20000, 0.01));
      expect(r.total, closeTo(120000, 0.01));
    });

    test('KDV sıfırsa toplam net komisyona eşit', () {
      final r = Calc.commission(3000000, 2.5, kdvPercent: 0);
      expect(r.net, closeTo(75000, 0.01));
      expect(r.kdv, 0);
      expect(r.total, closeTo(75000, 0.01));
    });
  });

  group('kira getirisi', () {
    test('giderisiz: brüt ve net aynı, geri dönüş 16,67 yıl', () {
      final r = Calc.rentalYield(5000000, 25000);
      expect(r.grossPercent, closeTo(6.0, 0.001));
      expect(r.netPercent, closeTo(6.0, 0.001));
      expect(r.paybackYears, closeTo(16.667, 0.001));
    });

    test('fiyat sıfırsa her şey sıfır, geri dönüş yok', () {
      final r = Calc.rentalYield(0, 25000);
      expect(r.grossPercent, 0);
      expect(r.netPercent, 0);
      expect(r.paybackYears, isNull);
    });

    test('gider kiradan büyükse net getiri negatif, geri dönüş yok', () {
      final r = Calc.rentalYield(5000000, 2000, monthlyExpense: 3000);
      expect(r.grossPercent, closeTo(0.48, 0.001));
      expect(r.netPercent, closeTo(-0.24, 0.001));
      expect(r.paybackYears, isNull);
    });
  });

  group('kapora', () {
    test('kapora fiyatı aşarsa kalan bedel 0 olur', () {
      final r = Calc.depositSettlement(1000000, 1200000);
      expect(r.remaining, 0);
      expect(r.refund, closeTo(1200000, 0.01));
    });

    test('ceza %100 üstündeyse iade 0 olur', () {
      final r =
          Calc.depositSettlement(5000000, 250000, cancelPenaltyPercent: 150);
      expect(r.remaining, closeTo(4750000, 0.01));
      expect(r.refund, 0);
    });

    test('ceza yoksa kaporanın tamamı iade edilir', () {
      final r = Calc.depositSettlement(5000000, 250000);
      expect(r.refund, closeTo(250000, 0.01));
    });
  });
}
