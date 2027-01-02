/// Kapanış bankasındaki benzer satış.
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

  /// 100 eksi ölçülen ortalama sapma (yüzde).
  final int confidence;
  final int usedCount;
  final List<String> explanation;
}
