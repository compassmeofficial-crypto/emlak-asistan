import 'dart:math' as math;

import 'emsal_bank.dart';
import 'models.dart';

/// Yatırım sunumunun danışman tarafından girilen varsayımları.
class YatirimGirdi {
  const YatirimGirdi({
    required this.alisFiyati,
    required this.aylikKira,
    this.aylikGider = 0,
    this.alisMasrafiYuzde = 0,
    required this.yil,
  });

  final double alisFiyati;
  final double aylikKira;
  final double aylikGider;

  /// Tapu harcı, komisyon vb. toplam alım masrafı (fiyatın yüzdesi).
  /// Güncel oranları mevzuattan doğrulayın; burada varsayılan 0'dır.
  final double alisMasrafiYuzde;
  final int yil;
}

/// Tek bir senaryo: yıllık değer ve kira artışı (yüzde).
class Senaryo {
  const Senaryo(this.ad,
      {required this.degerArtisYuzde, required this.kiraArtisYuzde});
  final String ad;
  final double degerArtisYuzde;
  final double kiraArtisYuzde;
}

class YilSatiri {
  const YilSatiri(this.yil, this.deger, this.netKira);
  final int yil;
  final double deger;
  final double netKira;
}

class YatirimSonuc {
  const YatirimSonuc.gecersiz()
      : ok = false,
        yatirilan = 0,
        sonDeger = 0,
        toplamNetKira = 0,
        toplamKazanc = 0,
        toplamGetiriYuzde = 0,
        yillikBilesikYuzde = null,
        yillar = const [];

  const YatirimSonuc({
    required this.yatirilan,
    required this.sonDeger,
    required this.toplamNetKira,
    required this.toplamKazanc,
    required this.toplamGetiriYuzde,
    required this.yillikBilesikYuzde,
    required this.yillar,
  }) : ok = true;

  final bool ok;

  /// Alış fiyatı + alım masrafı.
  final double yatirilan;
  final double sonDeger;
  final double toplamNetKira;

  /// Son değer + toplam net kira − yatırılan.
  final double toplamKazanc;
  final double toplamGetiriYuzde;

  /// Yaklaşık yıllık bileşik getiri; nakit akışının zamanlamasını yok sayar.
  final double? yillikBilesikYuzde;
  final List<YilSatiri> yillar;
}

class KiraGetirisi {
  const KiraGetirisi(this.brutYuzde, this.netYuzde, this.geriDonusYili);
  final double brutYuzde;
  final double netYuzde;
  final double? geriDonusYili;
}

class Yatirim {
  static const maxYil = 30;

  static const yasalUyari =
      'Bu sunum bilgilendirme amaçlıdır. Yatırım danışmanlığı, vergi veya hukuk '
      'tavsiyesi ya da resmi değerleme (ekspertiz) raporu değildir. Senaryolar '
      'danışmanın girdiği varsayımlara dayanır; gerçekleşeceği garanti edilmez. '
      'Geçmiş performans gelecekteki sonucu göstermez.';

  /// Birinci yılın kirası [YatirimGirdi.aylikKira]; sonraki yıllarda [Senaryo.kiraArtisYuzde]
  /// kadar artar. Gider sabit varsayılır. Değer her yıl bileşik artar.
  static YatirimSonuc hesapla(YatirimGirdi g, Senaryo s) {
    if (g.alisFiyati <= 0 ||
        g.yil < 1 ||
        g.yil > maxYil ||
        g.aylikKira < 0 ||
        g.aylikGider < 0 ||
        g.alisMasrafiYuzde < 0) {
      return const YatirimSonuc.gecersiz();
    }
    final yatirilan = g.alisFiyati * (1 + g.alisMasrafiYuzde / 100);
    final yillar = <YilSatiri>[];
    var toplamKira = 0.0;
    for (var k = 1; k <= g.yil; k++) {
      final deger = g.alisFiyati * math.pow(1 + s.degerArtisYuzde / 100, k);
      final kira = g.aylikKira * math.pow(1 + s.kiraArtisYuzde / 100, k - 1);
      final net = (kira - g.aylikGider) * 12;
      toplamKira += net;
      yillar.add(YilSatiri(k, deger.toDouble(), net));
    }
    final son = yillar.last.deger;
    final kazanc = son - yatirilan + toplamKira;
    final oran = (son + toplamKira) / yatirilan;
    return YatirimSonuc(
      yatirilan: yatirilan,
      sonDeger: son,
      toplamNetKira: toplamKira,
      toplamKazanc: kazanc,
      toplamGetiriYuzde: kazanc / yatirilan * 100,
      yillikBilesikYuzde:
          oran > 0 ? (math.pow(oran, 1 / g.yil) - 1).toDouble() * 100 : null,
      yillar: yillar,
    );
  }

  static KiraGetirisi kiraGetirisi(YatirimGirdi g) {
    if (g.alisFiyati <= 0) return const KiraGetirisi(0, 0, null);
    final brut = g.aylikKira * 12;
    final net = (g.aylikKira - g.aylikGider) * 12;
    return KiraGetirisi(brut / g.alisFiyati * 100, net / g.alisFiyati * 100,
        net > 0 ? g.alisFiyati / net : null);
  }
}

/// Mülkün birim fiyatının, kapanmış emsallerin ortancasına göre konumu.
class FiyatKonumu {
  const FiyatKonumu._(
      this.emsalSayisi, this.mulkBirim, this.medyanBirim, this.farkYuzde);

  final int emsalSayisi;
  final double mulkBirim;
  final double? medyanBirim;
  final double? farkYuzde;

  /// Değerleme motoruyla aynı eşik.
  static const minEmsal = 3;
  static const esikYuzde = 3.0;

  bool get yeterli => farkYuzde != null;

  String get metin {
    final f = farkYuzde;
    if (f == null) {
      return 'Karşılaştırma için yeterli emsal yok ($emsalSayisi/$minEmsal).';
    }
    final a = f.abs().round();
    if (f >= esikYuzde) {
      return 'Birim fiyat, bölgedeki kapanmış emsallerin ortancasının %$a üstünde.';
    }
    if (f <= -esikYuzde) {
      return 'Birim fiyat, bölgedeki kapanmış emsallerin ortancasının %$a altında.';
    }
    return 'Birim fiyat, bölgedeki kapanmış emsallerle uyumlu.';
  }

  static FiyatKonumu hesapla(Mulk m, Iterable<Mulk> havuz, {DateTime? now}) {
    final birim = m.m2 > 0 ? m.fiyat / m.m2 : 0.0;
    if (m.fiyat <= 0 || m.m2 <= 0) return FiyatKonumu._(0, birim, null, null);
    final emsaller = EmsalBank.select(m, havuz, now: now);
    final birimler = [for (final e in emsaller) e.comp.price / e.comp.areaM2]
      ..sort();
    if (birimler.length < minEmsal) {
      return FiyatKonumu._(birimler.length, birim, null, null);
    }
    final n = birimler.length;
    final medyan = n.isOdd
        ? birimler[n ~/ 2]
        : (birimler[n ~/ 2 - 1] + birimler[n ~/ 2]) / 2;
    return FiyatKonumu._(n, birim, medyan, (birim / medyan - 1) * 100);
  }
}
