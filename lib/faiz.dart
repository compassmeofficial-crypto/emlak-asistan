import 'dart:convert';
import 'dart:math' as math;

/// TCMB EVDS: yeni açılan konut kredilerinin ağırlıklı ortalama yıllık faizi (haftalık seri).
/// Bu bir piyasa ortalamasıdır; bankanın size vereceği teklif farklı olabilir.
class FaizNokta {
  const FaizNokta(this.tarih, this.yillikYuzde);
  final DateTime tarih;
  final double yillikYuzde;

  /// Yıllık bileşik orana denk aylık oran: (1 + yıllık)^(1/12) − 1 (yüzde olarak).
  /// TCMB faiz oranlarını yıllık bileşik verir; kredi taksit formülü de aylık bileşik çalışır.
  double get aylikYaklasik => (math.pow(1 + yillikYuzde / 100, 1 / 12) - 1) * 100;
}

class FaizVeri {
  FaizVeri._(this.noktalar);
  final List<FaizNokta> noktalar;

  static FaizVeri coz(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final liste = <FaizNokta>[];
    for (final e in m['veri'] as List) {
      final t = _tarih(e[0] as String);
      if (t != null) liste.add(FaizNokta(t, (e[1] as num).toDouble()));
    }
    liste.sort((a, b) => a.tarih.compareTo(b.tarih));
    return FaizVeri._(liste);
  }

  /// "11-12-2026" biçimini okur.
  static DateTime? _tarih(String s) {
    final p = s.split('-');
    if (p.length != 3) return null;
    final g = int.tryParse(p[0]), a = int.tryParse(p[1]), y = int.tryParse(p[2]);
    if (g == null || a == null || y == null) return null;
    return DateTime(y, a, g);
  }

  FaizNokta? get son => noktalar.isEmpty ? null : noktalar.last;

  /// Son noktadan önceki, yaklaşık [hafta] hafta öncesine en yakın nokta.
  FaizNokta? oncesi(int hafta) {
    if (noktalar.length <= hafta) return null;
    return noktalar[noktalar.length - 1 - hafta];
  }
}
