import 'emsal_bank.dart';
import 'models.dart';

/// Haritadaki noktanın yakınındaki aktif portföy kaydı.
class YakinMulk {
  const YakinMulk(this.mulk, this.km);
  final Mulk mulk;
  final double km;
}

/// Seçilen noktanın çevresindeki danışmanın kendi verisinden özet.
class CevreOzet {
  const CevreOzet({
    required this.emsaller,
    required this.aktifler,
    this.medyanBirim,
    this.minBirim,
    this.maxBirim,
  });

  /// Kapanmış işlerden seçilen emsaller (yakından uzağa).
  final List<BankComp> emsaller;

  /// Aynı tür/işlemdeki yakın aktif ilanlar (yakından uzağa).
  final List<YakinMulk> aktifler;

  /// Emsallerin TL/m² değerleri. Emsal yoksa null (sayı uydurulmaz).
  final double? medyanBirim, minBirim, maxBirim;

  /// Değerleme motoruyla aynı eşik: 3'ten az emsal güvenilir sayılmaz.
  bool get azVeri => emsaller.length < 3;
}

class Cevre {
  static double? medyan(List<double> v) {
    if (v.isEmpty) return null;
    final s = [...v]..sort();
    final n = s.length;
    return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
  }

  static CevreOzet analiz({
    required double lat,
    required double lon,
    required String tur,
    required String islem,
    double m2 = 0,
    required Iterable<Mulk> pool,
    DateTime? now,
  }) {
    final hedef = Mulk(tur: tur, islem: islem, enlem: lat, boylam: lon, m2: m2);
    final emsaller = EmsalBank.select(hedef, pool, now: now);

    final aktifler = <YakinMulk>[];
    for (final m in pool) {
      if (m.durum != 'aktif' || m.tur != tur || m.islem != islem) continue;
      if (m.enlem == null || m.boylam == null) continue;
      final km = haversineKm(lat, lon, m.enlem!, m.boylam!);
      if (km <= EmsalBank.maxKm) aktifler.add(YakinMulk(m, km));
    }
    aktifler.sort((a, b) => a.km.compareTo(b.km));

    final birim = [for (final e in emsaller) e.comp.price / e.comp.areaM2];
    return CevreOzet(
      emsaller: emsaller,
      aktifler: aktifler,
      medyanBirim: medyan(birim),
      minBirim: birim.isEmpty ? null : birim.reduce((a, b) => a < b ? a : b),
      maxBirim: birim.isEmpty ? null : birim.reduce((a, b) => a > b ? a : b),
    );
  }
}
