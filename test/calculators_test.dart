import 'package:emlak_asistan/calculators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('komisyon: iki taraf, %20 KDV', () {
    final r = Calc.commission(5000000, 2, kdvPercent: 20, sides: 2);
    expect(r.net, closeTo(200000, 0.01));
    expect(r.kdv, closeTo(40000, 0.01));
    expect(r.total, closeTo(240000, 0.01));
  });

  test('kira getirisi: brüt, net ve geri dönüş süresi', () {
    final r = Calc.rentalYield(5000000, 25000, monthlyExpense: 2000);
    expect(r.grossPercent, closeTo(6.0, 0.001));
    expect(r.netPercent, closeTo(5.52, 0.001));
    expect(r.paybackYears, closeTo(18.115, 0.001));
  });

  test('net gelir sıfırsa geri dönüş süresi yok', () {
    final r = Calc.rentalYield(5000000, 2000, monthlyExpense: 2000);
    expect(r.paybackYears, isNull);
  });

  test('kapora mahsubu ve cayma iadesi', () {
    final r =
        Calc.depositSettlement(5000000, 250000, cancelPenaltyPercent: 10);
    expect(r.remaining, closeTo(4750000, 0.01));
    expect(r.refund, closeTo(225000, 0.01));
  });
}
