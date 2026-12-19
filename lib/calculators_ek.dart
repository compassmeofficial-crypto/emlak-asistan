import 'l10n.dart';
import 'dart:math' as math;

/// Emlakçının günlük işinde işine yarayan ek hesaplar. Hepsi saf fonksiyondur
/// ve yaklaşık/bilgi amaçlıdır; resmi işlemlerde güncel mevzuat esas alınmalıdır.
class KrediSonuc {
  const KrediSonuc(this.taksit, this.toplamOdeme, this.toplamFaiz);
  final double taksit;
  final double toplamOdeme;
  final double toplamFaiz;
}

class TapuSonuc {
  const TapuSonuc(this.aliciHarc, this.saticiHarc, this.aliciToplam, this.saticiToplam);
  final double aliciHarc;
  final double saticiHarc;
  final double aliciToplam;
  final double saticiToplam;
}

class BirimFiyatSonuc {
  const BirimFiyatSonuc(this.m2Fiyat, this.pazarlikliFiyat, this.pazarlikliM2);
  final double m2Fiyat;
  final double pazarlikliFiyat;
  final double pazarlikliM2;
}

class KiraArtisSonuc {
  const KiraArtisSonuc(this.yeniKira, this.fark, this.yillikFark);
  final double yeniKira;
  final double fark;
  final double yillikFark;
}

enum AlanBirimi {
  m2('calculators_ek.metrekare_m2', 1),
  ar('calculators_ek.ar', 100),
  donum('calculators_ek.donum_dekar', 1000),
  hektar('calculators_ek.hektar', 10000);

  const AlanBirimi(this.anahtar, this.m2Karsiligi);
  final String anahtar;

  /// Görünen ad, seçili dilde.
  String get ad => L.t(anahtar);
  final double m2Karsiligi;
}

class CalcEk {
  /// Yıllık bileşik orandan (yüzde) eşdeğer aylık orana (yüzde): (1+y)^(1/12) − 1.
  static double yillikdenAylik(double yillikYuzde) =>
      (math.pow(1 + yillikYuzde / 100, 1 / 12).toDouble() - 1) * 100;

  /// Aylık orandan (yüzde) eşdeğer yıllık bileşik orana (yüzde): (1+a)^12 − 1.
  static double aylikdanYillik(double aylikYuzde) =>
      (math.pow(1 + aylikYuzde / 100, 12).toDouble() - 1) * 100;

  /// Eşit taksitli kredi: taksit = P·r / (1 − (1+r)^−n). r aylık faiz (yüzde olarak verilir).
  /// Dosya masrafı, sigorta gibi ek giderler dahil değildir.
  static KrediSonuc kredi(double anapara, double aylikFaizYuzde, int vadeAy) {
    if (anapara <= 0 || vadeAy <= 0) return const KrediSonuc(0, 0, 0);
    final r = aylikFaizYuzde / 100;
    final taksit = r == 0
        ? anapara / vadeAy
        : anapara * r / (1 - math.pow(1 + r, -vadeAy).toDouble());
    final toplam = taksit * vadeAy;
    return KrediSonuc(taksit, toplam, toplam - anapara);
  }

  /// Tapu harcı: beyan edilen bedel üzerinden alıcı ve satıcı için ayrı oranlarla
  /// (yasal oran her biri için genelde %2'dir; güncel oranı doğrulayın) + sabit masraflar.
  static TapuSonuc tapu(
    double beyanBedeli, {
    double aliciOran = 2,
    double saticiOran = 2,
    double aliciDigerMasraf = 0,
    double saticiDigerMasraf = 0,
  }) {
    final a = beyanBedeli * aliciOran / 100;
    final s = beyanBedeli * saticiOran / 100;
    return TapuSonuc(a, s, a + aliciDigerMasraf, s + saticiDigerMasraf);
  }

  /// Alan çevirisi (1 dönüm = 1000 m²; yöresel dönüm farklı olabilir).
  static double alanCevir(double deger, AlanBirimi kaynak, AlanBirimi hedef) =>
      deger * kaynak.m2Karsiligi / hedef.m2Karsiligi;

  /// Brüt m²'den net m²: kayıp oranı (duvar, ortak alan payı) yüzde olarak.
  static double netM2(double brut, double kayipYuzde) => brut * (1 - kayipYuzde / 100);

  /// Net m²'den brüt m².
  static double brutM2(double net, double kayipYuzde) {
    final oran = 1 - kayipYuzde / 100;
    return oran <= 0 ? 0 : net / oran;
  }

  /// m² fiyatı ve pazarlık sonrası fiyat.
  static BirimFiyatSonuc birimFiyat(double fiyat, double m2, {double pazarlikYuzde = 0}) {
    if (m2 <= 0) return const BirimFiyatSonuc(0, 0, 0);
    final p = fiyat * (1 - pazarlikYuzde / 100);
    return BirimFiyatSonuc(fiyat / m2, p, p / m2);
  }

  /// Kira artışı: eski kira × (1 + oran). Oran, kullanıcının girdiği güncel orandır
  /// (yasal üst sınır TÜİK 12 aylık TÜFE ortalamasıdır; güncel değeri TÜİK'ten doğrulayın).
  static KiraArtisSonuc kiraArtis(double eskiKira, double artisYuzde) {
    final yeni = eskiKira * (1 + artisYuzde / 100);
    return KiraArtisSonuc(yeni, yeni - eskiKira, (yeni - eskiKira) * 12);
  }
}
