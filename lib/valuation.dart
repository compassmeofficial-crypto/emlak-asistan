import 'l10n.dart';
import 'dart:math' as math;

/// Değerlemesi istenen mülk.
class SubjectProperty {
  const SubjectProperty({
    required this.areaM2,
    this.buildingAge,
    this.floor,
    this.totalFloors,
    this.hasElevator,
    this.hasParking,
  });

  final double areaM2;
  final int? buildingAge;
  final int? floor;
  final int? totalFloors;
  final bool? hasElevator;
  final bool? hasParking;
}

/// Danışmanın girdiği emsal (benzer satış veya ilan).
class EmsalVeri {
  const EmsalVeri({
    required this.areaM2,
    required this.price,
    this.distanceKm = 0,
    this.ageDays = 0,
    this.buildingAge,
    this.floor,
    this.totalFloors,
    this.hasElevator,
    this.hasParking,
  });

  final double areaM2;
  final double price;
  final double distanceKm;
  final int ageDays;
  final int? buildingAge;
  final int? floor;
  final int? totalFloors;
  final bool? hasElevator;
  final bool? hasParking;

  double get unitPrice => price / areaM2;
}

class ValuationResult {
  const ValuationResult({
    required this.ok,
    this.low = 0,
    this.mid = 0,
    this.high = 0,
    this.confidence = 0,
    this.usedCount = 0,
    this.explanation = const [],
  });

  factory ValuationResult.fail(String message) =>
      ValuationResult(ok: false, explanation: [message]);

  final bool ok;
  final double low;
  final double mid;
  final double high;

  /// 0-100 arası güven puanı.
  final int confidence;
  final int usedCount;
  final List<String> explanation;
}

/// v1 istatistiksel değerleme motoru.
///
/// Her emsalin birim fiyatı, değerlenen mülkün özelliklerine göre düzeltilir;
/// sonra yakınlık ve tazelik ağırlıklı medyan alınır. Katsayılar başlangıç
/// varsayımıdır, kapanış verisi biriktikçe kalibre edilmelidir.
class ValuationEngine {
  static const int minComps = 3;

  // Başlangıç katsayıları.
  static const double ageStepYears = 5;
  static const double ageStepEffect = 0.015;
  static const double ageMaxEffect = 0.15;
  static const double lowFloorEffect = -0.05;
  static const double topFloorEffect = -0.02;
  static const double noElevatorEffect = -0.04;
  static const double parkingEffect = 0.03;
  static const double freshnessDays = 180;

  /// Bundan uzak ya da eski emsal hesaba girmez: başka bir piyasayı anlatır.
  static const double enUzakKm = 10;
  static const int enEskiGun = 730;

  /// Emsaller uzaksa güven puanı ne olursa olsun bunu geçemez: 1 km'ye kadar 100, 3 km'de 60, 10 km'de 30.
  static double mesafeTavani(double km) {
    if (km <= 1) return 100;
    if (km <= 3) return 100 - (km - 1) * 20;
    return _clamp(60 - (km - 3) * 30 / 7, 30, 60);
  }

  static double _clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  static double ageFactor(int? compAge, int? subjectAge) {
    if (compAge == null || subjectAge == null) return 1.0;
    final raw = (compAge - subjectAge) / ageStepYears * ageStepEffect;
    return 1 + _clamp(raw, -ageMaxEffect, ageMaxEffect);
  }

  static double floorEffect(int? floor, int? totalFloors) {
    if (floor == null) return 0;
    if (floor <= 0) return lowFloorEffect;
    if (totalFloors != null && totalFloors > 1 && floor >= totalFloors) {
      return topFloorEffect;
    }
    return 0;
  }

  static double elevatorEffect(int? floor, bool? elevator) {
    if (floor == null || elevator == null) return 0;
    return (!elevator && floor >= 4) ? noElevatorEffect : 0;
  }

  static double parkingEffectOf(bool? parking) =>
      parking == true ? parkingEffect : 0;

  /// Emsalin birim fiyatını değerlenen mülke taşıyan çarpan.
  static double factor(SubjectProperty s, EmsalVeri c) {
    final f = (1 + floorEffect(s.floor, s.totalFloors)) /
        (1 + floorEffect(c.floor, c.totalFloors));
    final e = (1 + elevatorEffect(s.floor, s.hasElevator)) /
        (1 + elevatorEffect(c.floor, c.hasElevator));
    final p = (1 + parkingEffectOf(s.hasParking)) /
        (1 + parkingEffectOf(c.hasParking));
    return ageFactor(c.buildingAge, s.buildingAge) * f * e * p;
  }

  static double weightedQuantile(
      List<double> values, List<double> weights, double q) {
    final idx = List<int>.generate(values.length, (i) => i)
      ..sort((a, b) => values[a].compareTo(values[b]));
    var total = 0.0;
    for (final w in weights) {
      total += w;
    }
    var cum = 0.0;
    for (final i in idx) {
      cum += weights[i];
      if (cum >= q * total - 1e-12) return values[i];
    }
    return values[idx.last];
  }

  static double _median(List<double> xs) {
    final s = List<double>.from(xs)..sort();
    final n = s.length;
    if (n.isOdd) return s[n ~/ 2];
    return (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
  }

  /// [bugune]: emsalin kaç gün önceki fiyatını bugüne taşıyan çarpan (resmî bölge verisinden); yoksa fiyat olduğu gibi kalır.
  static ValuationResult compute(SubjectProperty s, List<EmsalVeri> comps, {double Function(int gun)? bugune}) {
    if (s.areaM2 <= 0) {
      return ValuationResult.fail(L.t('valuation.mulkun_m2_degeri_girilmeli'));
    }
    final dolu = comps.where((c) => c.areaM2 > 0 && c.price > 0).toList();
    final valid = dolu.where((c) => c.distanceKm <= enUzakKm && c.ageDays <= enEskiGun).toList();
    final elenen = dolu.length - valid.length;
    final elenenNotu = L.t('valuation.emsal_elendi', {'n': elenen, 'km': enUzakKm.round()});
    if (valid.length < minComps) {
      return ValuationResult.fail([
        L.t('valuation.en_az_n_emsal_gerekli', {'min': minComps, 'n': valid.length}),
        if (elenen > 0) elenenNotu,
      ].join('\n'));
    }

    final adjusted = <double>[];
    final weights = <double>[];
    var adjustedCount = 0, tasinan = 0;
    for (final c in valid) {
      final k = factor(s, c);
      if ((k - 1).abs() > 1e-9) adjustedCount++;
      final g = bugune?.call(c.ageDays) ?? 1.0;
      if ((g - 1).abs() > .005) tasinan++;
      adjusted.add(c.unitPrice * k * g);
      weights.add((1 / (1 + c.distanceKm)) * math.exp(-c.ageDays / freshnessDays));
    }

    final n = valid.length;
    final unitLow = weightedQuantile(adjusted, weights, 0.25);
    final unitMid = weightedQuantile(adjusted, weights, 0.5);
    final unitHigh = weightedQuantile(adjusted, weights, 0.75);

    var mean = 0.0;
    for (final v in adjusted) {
      mean += v;
    }
    mean /= n;
    var variance = 0.0;
    for (final v in adjusted) {
      variance += (v - mean) * (v - mean);
    }
    final cv = math.sqrt(variance / n) / mean;
    final medDist = _median(valid.map((c) => c.distanceKm).toList());
    final medAge = _median(valid.map((c) => c.ageDays.toDouble()).toList());

    final nScore = 40.0 * math.min(n, 8) / 8;
    final dScore = 30.0 * _clamp(1 - cv / 0.25, 0, 1);
    final pScore = 15.0 * _clamp(1 - medDist / 2, 0, 1);
    final fScore = 15.0 * _clamp(1 - medAge / 365, 0, 1);
    final confidence = math.min(nScore + dScore + pScore + fScore, mesafeTavani(medDist)).round();

    final notes = <String>[
      L.t('valuation.n_emsal_kullanildi', {'n': n, 'birim': unitMid.round(), 'm2': s.areaM2.toStringAsFixed(0)}),
      L.t('valuation.duzeltme_uygulanan', {'a': adjustedCount, 'n': n}),
    ];
    if (tasinan > 0) notes.add(L.t('valuation.fiyat_bugune_tasindi', {'n': tasinan}));
    if (elenen > 0) notes.add(elenenNotu);
    if (n < 5) {
      notes.add(L.t('valuation.emsal_sayisi_az_8_ve'));
    }
    if (cv > 0.15) {
      notes.add(L.t('valuation.fiyatlar_uzak', {'cv': (cv * 100).round()}));
    }
    if (medDist > 1) {
      notes.add(L.t('valuation.emsaller_km_uzakta', {'km': medDist.toStringAsFixed(1)}));
    }
    if (medAge > freshnessDays) {
      notes.add(L.t('valuation.emsaller_eski', {'gun': medAge.round()}));
    }

    return ValuationResult(
      ok: true,
      low: unitLow * s.areaM2,
      mid: unitMid * s.areaM2,
      high: unitHigh * s.areaM2,
      confidence: confidence,
      usedCount: n,
      explanation: notes,
    );
  }
}
