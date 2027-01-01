import 'l10n.dart';
import 'dart:math' as math;

import 'matching.dart';
import 'models.dart';
import 'widgets.dart' show latinRakam;
import 'valuation.dart';

/// İki koordinat arasındaki kuş uçuşu mesafe (km).
double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

/// "41.0082, 28.9784" gibi Google Haritalar'dan kopyalanan metni çözer.
/// Türkiye sınırları dışındaki değerleri geçersiz sayar.
({double lat, double lon})? parseLatLng(String input) {
  final m = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[,;\s]\s*(-?\d+(?:\.\d+)?)\s*$')
      .firstMatch(input);
  if (m == null) return null;
  final lat = double.parse(m.group(1)!);
  final lon = double.parse(m.group(2)!);
  if (lat < 35 || lat > 43 || lon < 25 || lon > 45) return null;
  return (lat: lat, lon: lon);
}

/// Elle yazılan koordinat: ondalık virgülle de olur ("37,0344 27,4305", "37,0344; 27,4305").
({double lat, double lon})? koordinatOku(String yazi) {
  final t = latinRakam(yazi.trim());
  return parseLatLng(t) ??
      parseLatLng(t.replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}').replaceAll(RegExp(r'[°NEKDnekd]'), ' ').trim());
}

/// Bankadan seçilmiş bir emsal ve nereden geldiğini açıklayan bilgiler.
class BankComp {
  const BankComp({
    required this.mulk,
    required this.comp,
    required this.distanceEstimated,
    required this.usedListingPrice,
  });

  final Mulk mulk;
  final EmsalVeri comp;

  /// Koordinat yoksa mahalle/ilçe eşleşmesinden tahmin edilen mesafe.
  final bool distanceEstimated;

  /// Kapanış fiyatı girilmediği için ilan fiyatı kullanıldı.
  final bool usedListingPrice;

  String get etiket {
    final parts = <String>[L.t('emsal_bank.kapanis_bankasi')];
    if (usedListingPrice) parts.add(L.t('emsal_bank.ilan_fiyati'));
    if (distanceEstimated) parts.add(L.t('emsal_bank.tahmini_mesafe'));
    return parts.join(' · ');
  }
}

/// Danışmanın kapattığı işlerden otomatik emsal seçer.
class EmsalBank {
  static const double maxKm = 3.0;
  static const int maxAgeDays = 365;
  static const int maxCount = 10;
  static const double areaTolerance = 0.35;

  /// Koordinat yokken aynı mahalle / aynı ilçe için varsayılan mesafeler.
  static const double sameMahalleKm = 0.5;
  static const double sameIlceKm = 2.0;

  static List<BankComp> select(
    Mulk subject,
    Iterable<Mulk> pool, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final out = <BankComp>[];

    for (final m in pool) {
      if (m.id != null && m.id == subject.id) continue;
      if (!m.kapandi) continue;
      if (m.islem != subject.islem || m.tur != subject.tur) continue;
      if (m.m2 <= 0) continue;

      final usedListing = m.kapanisFiyat == null || m.kapanisFiyat! <= 0;
      final price = usedListing ? m.fiyat : m.kapanisFiyat!;
      if (price <= 0) continue;

      if (subject.m2 > 0) {
        final diff = (m.m2 - subject.m2).abs() / subject.m2;
        if (diff > areaTolerance) continue;
      }

      final date = m.kapanisTarih ?? m.olusturma;
      final days = math.max(0, today.difference(date).inDays);
      if (days > maxAgeDays) continue;

      double km;
      var estimated = false;
      if (subject.enlem != null &&
          subject.boylam != null &&
          m.enlem != null &&
          m.boylam != null) {
        km = haversineKm(subject.enlem!, subject.boylam!, m.enlem!, m.boylam!);
      } else {
        final sameIlce = subject.ilce.trim().isNotEmpty &&
            trNorm(subject.ilce) == trNorm(m.ilce) &&
            trNorm(subject.il) == trNorm(m.il);
        if (!sameIlce) continue;
        final sameMah = subject.mahalle.trim().isNotEmpty &&
            trNorm(subject.mahalle) == trNorm(m.mahalle);
        km = sameMah ? sameMahalleKm : sameIlceKm;
        estimated = true;
      }
      if (km > maxKm) continue;

      out.add(BankComp(
        mulk: m,
        distanceEstimated: estimated,
        usedListingPrice: usedListing,
        comp: EmsalVeri(
          areaM2: m.m2,
          price: price,
          distanceKm: km,
          ageDays: days,
          buildingAge: m.binaYasi,
          floor: m.kat,
          totalFloors: m.toplamKat,
          hasElevator: m.asansor,
          hasParking: m.otopark,
        ),
      ));
    }

    // Yakın ve yeni olan önce; eşitlikte kapanış fiyatlı olan önce.
    out.sort((a, b) {
      final c = a.comp.distanceKm.compareTo(b.comp.distanceKm);
      if (c != 0) return c;
      final d = a.comp.ageDays.compareTo(b.comp.ageDays);
      if (d != 0) return d;
      return (a.usedListingPrice ? 1 : 0).compareTo(b.usedListingPrice ? 1 : 0);
    });
    return out.length > maxCount ? out.sublist(0, maxCount) : out;
  }
}

/// CSV / Excel'den yapıştırılan emsal satırlarının sonucu.
class CsvResult {
  const CsvResult(this.comps, this.errors);
  final List<EmsalVeri> comps;
  final List<String> errors;
}

/// Başlık satırlı emsal listesini çözer. Ayraç: sekme, noktalı virgül veya virgül.
///
/// Tanınan sütunlar: alan (m2), fiyat, uzaklik (km), gun, yas, kat,
/// toplam_kat, asansor, otopark. Alan ve fiyat zorunludur.
class EmsalCsv {
  static const _alias = {
    'alan': 'alan',
    'm2': 'alan',
    'brut': 'alan',
    'fiyat': 'fiyat',
    'bedel': 'fiyat',
    'uzaklik': 'km',
    'mesafe': 'km',
    'km': 'km',
    'gun': 'gun',
    'yas': 'yas',
    'binayasi': 'yas',
    'kat': 'kat',
    'toplamkat': 'toplam',
    'toplam': 'toplam',
    'asansor': 'asansor',
    'otopark': 'otopark',
    // İngilizce sütun adları (diğer dillerdeki örnekler bunları kullanır).
    'area': 'alan',
    'size': 'alan',
    'sqm': 'alan',
    'price': 'fiyat',
    'amount': 'fiyat',
    'distance': 'km',
    'days': 'gun',
    'age': 'yas',
    'buildingage': 'yas',
    'floor': 'kat',
    'totalfloors': 'toplam',
    'floors': 'toplam',
    'elevator': 'asansor',
    'lift': 'asansor',
    'parking': 'otopark',
  };

  static String _key(String s) => trNorm(s)
      .replaceAll('ş', 's')
      .replaceAll('ç', 'c')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('²', '2')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  static double? _num(String raw) {
    var s = raw.trim().replaceAll(' ', '').replaceAll('₺', '').replaceAll('TL', '');
    if (s.isEmpty) return null;
    if (s.contains(',')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
      s = s.replaceAll('.', '');
    }
    return double.tryParse(s);
  }

  static bool? _bool(String raw) {
    final v = trNorm(raw);
    if (v.isEmpty || v == '?') return null;
    if (const ['1', 'evet', 'var', 'true', 'e', 'yes', 'y'].contains(v)) return true;
    if (const ['0', 'hayir', 'yok', 'false', 'h', 'no', 'n'].contains(v)) return false;
    return null;
  }

  static CsvResult parse(String text) {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) {
      return CsvResult([], [L.t('emsal_bank.en_az_bir_baslik_ve')]);
    }
    final head = lines.first;
    final sep = head.contains('\t') ? '\t' : (head.contains(';') ? ';' : ',');
    final cols = head.split(sep).map((c) => _alias[_key(c)]).toList();
    if (!cols.contains('alan') || !cols.contains('fiyat')) {
      return CsvResult(
          [], [L.t('emsal_bank.baslikta_alan_ve_fiyat_sutunlari')]);
    }

    final comps = <EmsalVeri>[];
    final errors = <String>[];
    for (var i = 1; i < lines.length; i++) {
      final cells = lines[i].split(sep);
      String cell(String name) {
        final idx = cols.indexOf(name);
        return (idx < 0 || idx >= cells.length) ? '' : cells[idx];
      }

      final alan = _num(cell('alan'));
      final fiyat = _num(cell('fiyat'));
      if (alan == null || alan <= 0 || fiyat == null || fiyat <= 0) {
        errors.add(L.t('emsal_bank.satir_okunamadi', {'n': i + 1}));
        continue;
      }
      comps.add(EmsalVeri(
        areaM2: alan,
        price: fiyat,
        distanceKm: _num(cell('km')) ?? 0,
        ageDays: (_num(cell('gun')) ?? 0).round(),
        buildingAge: _num(cell('yas'))?.round(),
        floor: _num(cell('kat'))?.round(),
        totalFloors: _num(cell('toplam'))?.round(),
        hasElevator: _bool(cell('asansor')),
        hasParking: _bool(cell('otopark')),
      ));
    }
    return CsvResult(comps, errors);
  }
}
