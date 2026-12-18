class CommissionResult {
  const CommissionResult(this.net, this.kdv, this.total);
  final double net;
  final double kdv;
  final double total;
}

class YieldResult {
  const YieldResult(this.grossPercent, this.netPercent, this.paybackYears);
  final double grossPercent;
  final double netPercent;

  /// Net yıllık gelir sıfır veya negatifse null.
  final double? paybackYears;
}

class DepositResult {
  const DepositResult(this.remaining, this.refund);
  final double remaining;
  final double refund;
}

class Calc {
  /// Komisyon: satış bedeli × oran × taraf sayısı; KDV ayrıca eklenir.
  /// KDV oranı varsayılan %20'dir; güncel oranı mevzuattan doğrulayın.
  static CommissionResult commission(
    double price,
    double ratePercent, {
    double kdvPercent = 20,
    int sides = 1,
  }) {
    final net = price * ratePercent / 100 * sides;
    final kdv = net * kdvPercent / 100;
    return CommissionResult(net, kdv, net + kdv);
  }

  /// Kira getirisi: brüt = yıllık kira / fiyat; net = (kira - gider) × 12 / fiyat.
  static YieldResult rentalYield(
    double price,
    double monthlyRent, {
    double monthlyExpense = 0,
  }) {
    if (price <= 0) return const YieldResult(0, 0, null);
    final grossYear = monthlyRent * 12;
    final netYear = (monthlyRent - monthlyExpense) * 12;
    return YieldResult(
      grossYear / price * 100,
      netYear / price * 100,
      netYear > 0 ? price / netYear : null,
    );
  }

  /// Kapora mahsubu: kalan bedel ve cayma halinde iade edilecek tutar.
  /// Ceza oranı taraflar arasındaki sözleşmeye bağlıdır; hukuki tavsiye değildir.
  static DepositResult depositSettlement(
    double price,
    double deposit, {
    double cancelPenaltyPercent = 0,
  }) {
    final remaining = price - deposit;
    final refund = deposit * (1 - cancelPenaltyPercent / 100);
    return DepositResult(remaining < 0 ? 0 : remaining, refund < 0 ? 0 : refund);
  }
}
