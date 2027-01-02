import 'dart:math' as math;

import 'l10n.dart';
import 'matching.dart' show trNorm;
import 'models.dart';
import 'valuation.dart';

/// Kullanıcının aynı mahalle, tür ve işlemdeki mülklerinin grubu.
class MulkBolgesi {
  MulkBolgesi(Mulk m)
      : il = m.il.trim(),
        ilce = m.ilce.trim(),
        mahalle = m.mahalle.trim(),
        tur = m.tur,
        islem = m.islem;

  final String il, ilce, mahalle, tur, islem;

  bool get tamam => il.isNotEmpty && ilce.isNotEmpty && mahalle.isNotEmpty;
  String get anahtar => [trNorm(il), trNorm(ilce), trNorm(mahalle), tur, islem].join('|');
  String get ad => '$mahalle, $ilce';
}

/// Değeri yalnızca kullanıcının kendi mülklerinden çıkarır: aynı mahallede, aynı türde en az [enAz] mülk ister.
///
/// Yaş, kat, manzara gibi özellikler için hazır yüzde kullanılmaz; bu özellikleri değerlenen mülke benzeyen
/// mülklerin ağırlığı artar. Sonuç göstermeden önce yöntem aynı mülklerde denenir ve sapması ölçülür.
class BolgeDegeri {
  static const enAz = 5;
  static const enEskiGun = 730;

  /// Ölçülen ortalama sapma bundan büyükse fiyat gösterilmez.
  static const enCokSapma = 0.30;

  static double _fiyat(Mulk m) => m.kapandi && (m.kapanisFiyat ?? 0) > 0 ? m.kapanisFiyat! : m.fiyat;
  static bool gercek(Mulk m) => m.kapandi && (m.kapanisFiyat ?? 0) > 0;
  static int _gun(Mulk m, DateTime t) => math.max(0, t.difference(m.kapandi ? (m.kapanisTarih ?? m.olusturma) : m.olusturma).inDays);

  /// Fiyatı kullanılabilen mülkler. Yayından kaldırılanlar ve 2 yıldan eski kayıtlar sayılmaz.
  static List<Mulk> uygunlar(Iterable<Mulk> havuz, MulkBolgesi b, {int? haric, DateTime? simdi}) {
    final t = simdi ?? DateTime.now();
    return [
      for (final m in havuz)
        if (b.tamam &&
            (haric == null || m.id != haric) &&
            m.durum != 'pasif' &&
            m.m2 > 0 &&
            _fiyat(m) > 0 &&
            MulkBolgesi(m).anahtar == b.anahtar &&
            _gun(m, t) <= enEskiGun)
          m
    ];
  }

  /// Hızlı değerlemede seçilebilecek bölgeler; en çok mülkü olan önce.
  static List<(MulkBolgesi, int)> bolgeler(Iterable<Mulk> havuz, {DateTime? simdi}) {
    final l = <String, (MulkBolgesi, int)>{};
    for (final m in havuz) {
      final b = MulkBolgesi(m);
      if (!b.tamam || l.containsKey(b.anahtar)) continue;
      final n = uygunlar(havuz, b, simdi: simdi).length;
      if (n > 0) l[b.anahtar] = (b, n);
    }
    return l.values.toList()..sort((a, c) => c.$2.compareTo(a.$2));
  }

  /// Zemin ve altı 0, ara kat 1, en üst kat 2.
  static int _katSinifi(Mulk m) => m.kat <= 0 ? 0 : (m.toplamKat != null && m.toplamKat! > 1 && m.kat >= m.toplamKat! ? 2 : 1);

  /// [m], [a] mülküne ne kadar benziyor (0-1).
  static double benzerlik(Mulk a, Mulk m) {
    var w = a.m2 > 0 && m.m2 > 0 ? math.exp(-1.5 * math.log(m.m2 / a.m2).abs()) : 1.0;
    if (!a.yapili) return w * _manzaraPayi(a, m);
    w *= math.exp(-(a.binaYasi - m.binaYasi).abs() / 12);
    if (_katSinifi(a) != _katSinifi(m)) w *= .5;
    if (a.asansor != m.asansor) w *= .8;
    if (a.otopark != m.otopark) w *= .85;
    return w * _manzaraPayi(a, m);
  }

  static double _manzaraPayi(Mulk a, Mulk m) => a.manzara == m.manzara
      ? 1
      : a.manzara.isEmpty || m.manzara.isEmpty
          ? .7
          : .35;

  static double _birim(Mulk a, List<Mulk> l, Map<Mulk, double> birim) {
    var t = 0.0, w = 0.0;
    for (final m in l) {
      final k = benzerlik(a, m) + 1e-6;
      t += k * math.log(birim[m]!);
      w += k;
    }
    return math.exp(t / w);
  }

  /// [hedef] kendi bölgesindeki [havuz] mülkleriyle değerlenir. [bugune]: eski satış fiyatını bugüne taşıyan çarpan.
  static ValuationResult hesapla(Mulk hedef, Iterable<Mulk> havuz, {double Function(int gun)? bugune, DateTime? simdi}) {
    if (hedef.m2 <= 0) return ValuationResult.fail(L.t('valuation.mulkun_m2_degeri_girilmeli'));
    final b = MulkBolgesi(hedef);
    if (!b.tamam) return ValuationResult.fail(L.t('valuation.mahalle_yok'));
    final t = simdi ?? DateTime.now();
    final l = uygunlar(havuz, b, haric: hedef.id, simdi: t);
    if (l.length < enAz) {
      return ValuationResult.fail(L.t('valuation.bes_gerekli', {'bolge': b.ad, 'min': enAz, 'n': l.length}));
    }
    final birim = {for (final m in l) m: _fiyat(m) / m.m2 * (gercek(m) ? bugune?.call(_gun(m, t)) ?? 1 : 1)};

    // Her mülk sırayla gizlenir ve ötekilerle tahmin edilir.
    var sapma = 0.0;
    for (final m in l) {
      sapma += (_birim(m, [for (final x in l) if (!identical(x, m)) x], birim) / birim[m]! - 1).abs();
    }
    sapma /= l.length;
    final yuzde = (sapma * 100).round();
    if (sapma > enCokSapma) return ValuationResult.fail(L.t('valuation.cok_farkli', {'bolge': b.ad, 'n': yuzde}));

    final orta = _birim(hedef, l, birim) * hedef.m2;
    final pay = math.max(sapma, .05);
    final satis = l.where(gercek).length;
    return ValuationResult(
      ok: true,
      low: orta * (1 - pay),
      mid: orta,
      high: orta * (1 + pay),
      confidence: 100 - yuzde,
      usedCount: l.length,
      explanation: [
        L.t('valuation.baz_alindi', {'bolge': b.ad, 'n': l.length}),
        L.t('valuation.fiyat_kaynagi', {'s': satis, 'i': l.length - satis}),
        L.t('valuation.ozellik_notu'),
        if (hedef.manzara.isNotEmpty && !l.any((m) => m.manzara == hedef.manzara)) L.t('valuation.manzara_eksik'),
        L.t('valuation.sapma', {'n': yuzde}),
      ],
    );
  }
}
