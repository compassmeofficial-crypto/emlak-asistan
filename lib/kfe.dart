import 'l10n.dart';
import 'dart:convert';

import 'matching.dart' show trFold;

/// TCMB Konut Fiyat Endeksi (KFE) verisi.
///
/// Kaynak: TCMB EVDS. Değerler nominal (TL) endeks değerleridir, enflasyondan
/// arındırılmış değildir. Veri, `assets/data/kfe.json` dosyasından okunur.
class KfeNokta {
  const KfeNokta(this.yil, this.ay, this.deger);
  final int yil;
  final int ay;
  final double deger;

  /// Ardışık aylar arasında farkı 1 olan ay sayacı.
  int get ayNo => yil * 12 + ay;
}

class KfeSeri {
  KfeSeri(this.kod, this.ad, this.noktalar, [this.bolge]);

  /// Bölgenin kendi adı varsa (Andalucía); yoksa il adları kullanılır.
  final String? bolge;
  final String kod;
  final String ad;
  final List<KfeNokta> noktalar;

  /// "TR10 (İstanbul)" -> "İstanbul"; ana seri -> "Türkiye geneli".
  String get gorunenAd {
    if (kod == 'TP.KFE.TR') return L.t('kfe.turkiye_geneli');
    if (bolge != null) return bolge!;
    final m = RegExp(r'^\S+\s+\((.*)\)$').firstMatch(ad);
    return m != null ? m.group(1)! : ad;
  }

  /// Serinin kapsadığı iller: "TR32 (Aydın, Denizli, Muğla)" -> [Aydın, Denizli, Muğla].
  /// Ana (Türkiye) seri için boş liste.
  List<String> get iller {
    final m = RegExp(r'^\S+\s+\((.*)\)$').firstMatch(ad);
    if (m == null) return const [];
    return [for (final p in m.group(1)!.split(',')) p.trim()];
  }

  KfeNokta? get son => noktalar.isEmpty ? null : noktalar.last;

  /// Son değerin, [aySayisi] ay öncesine göre yüzde değişimi.
  /// Tam o ay yoksa (veri boşluğu) null döner; yaklaşık değer uydurmaz.
  double? degisim(int aySayisi) {
    final s = son;
    if (s == null) return null;
    final hedef = s.ayNo - aySayisi;
    for (final n in noktalar.reversed) {
      if (n.ayNo == hedef) return 100 * (s.deger / n.deger - 1);
      if (n.ayNo < hedef) break;
    }
    return null;
  }
}

class KfeVeri {
  KfeVeri(this.kaynak, this.cekilme, this.seriler);
  final String kaynak;
  final String cekilme;
  final List<KfeSeri> seriler;

  static KfeVeri coz(String metin) {
    final dynamic j = jsonDecode(metin);
    if (j is! Map || j['seriler'] is! List) {
      throw FormatException(L.t('kfe.kfe_verisi_beklenen_bicimde_degil'));
    }
    final seriler = <KfeSeri>[];
    for (final s in j['seriler'] as List) {
      final noktalar = <KfeNokta>[];
      for (final p in s['veri'] as List) {
        final t = (p[0] as String).split('-');
        noktalar.add(KfeNokta(int.parse(t[0]), int.parse(t[1]), (p[1] as num).toDouble()));
      }
      seriler.add(KfeSeri(s['kod'] as String, s['ad'] as String, noktalar, s['bolge'] as String?));
    }
    return KfeVeri((j['kaynak'] ?? '') as String, (j['cekilme'] ?? '') as String, seriler);
  }

  KfeSeri? seri(String kod) {
    for (final s in seriler) {
      if (s.kod == kod) return s;
    }
    return null;
  }

  /// TCMB'nin bölge serilerinde adı geçen tüm iller (alfabetik).
  List<String> get tumIller {
    final k = <String>{for (final s in seriler) ...s.iller};
    return k.toList()..sort(_trSirala);
  }

  /// İlin bağlı olduğu bölge serisi. TCMB KFE'yi il değil, bölge (NUTS-2) düzeyinde yayımlar;
  /// bu yüzden aynı bölgedeki iller aynı seriyi paylaşır.
  KfeSeri? ilSerisi(String il) {
    final k = trFold(il);
    for (final s in seriler) {
      if (s.iller.any((i) => trFold(i) == k)) return s;
    }
    return null;
  }

  static int _trSirala(String a, String b) {
    final x = trFold(a), y = trFold(b);
    return x.compareTo(y);
  }

  KfeSeri get turkiye => seri('TP.KFE.TR')!;

  /// Türkiye dışındaki bölgeler, [aySayisi] aylık değişime göre büyükten küçüğe.
  /// Değişimi hesaplanamayan seriler listeye alınmaz.
  List<KfeSeri> bolgelerDegisimeGore(int aySayisi) {
    final l = seriler
        .where((s) => s.kod != 'TP.KFE.TR' && s.degisim(aySayisi) != null)
        .toList();
    l.sort((a, b) => b.degisim(aySayisi)!.compareTo(a.degisim(aySayisi)!));
    return l;
  }
}

extension KfeBolge on KfeVeri {
  /// İl adına göre bölge serisi. "TR32 (Aydın, Denizli, Muğla)" gibi adlardaki
  /// il listesinden bulunur. Bulunamazsa null.
  KfeSeri? bolgeSerisi(String il) {
    final anahtar = _trAnahtar(il);
    if (anahtar.isEmpty) return null;
    for (final s in seriler) {
      if (s.kod == 'TP.KFE.TR') continue;
      final m = RegExp(r'\((.*)\)').firstMatch(s.ad);
      if (m == null) continue;
      for (final ad in m.group(1)!.split(',')) {
        if (_trAnahtar(ad) == anahtar) return s;
      }
    }
    return null;
  }
}

String _trAnahtar(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase()
    .trim();

extension KfeAy on KfeSeri {
  /// Tam o ayın endeks değeri; yoksa null.
  double? degerAy(int yil, int ay) {
    final hedef = yil * 12 + ay;
    for (final n in noktalar.reversed) {
      if (n.ayNo == hedef) return n.deger;
      if (n.ayNo < hedef) break;
    }
    return null;
  }
}
