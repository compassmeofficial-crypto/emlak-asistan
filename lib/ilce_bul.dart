import 'dart:convert';

import 'il_merkezleri.dart';
import 'matching.dart' show trFold;

/// Bir noktanın bulunduğu ilçe ve il.
class IlceYeri {
  const IlceYeri(this.il, this.ilce);
  final String il;

  /// Nokta hiçbir ilçe sınırına düşmezse (deniz, sınır hatası) null; il en yakın il merkezinden gelir.
  final String? ilce;

  /// "Haymana, Ankara" ya da yalnızca "Ankara".
  String get metin => ilce == null ? il : '$ilce, $il';
}

/// Arama sonucu: bir il ya da ilçe ve onu çevreleyen dikdörtgen (derece).
class YerSonuc {
  const YerSonuc(this.ad, this.il, this.ilMi, this.minLat, this.maxLat, this.minLon, this.maxLon);
  final String ad;
  final String il;
  final bool ilMi;
  final double minLat, maxLat, minLon, maxLon;

  /// "Bodrum, Muğla" ya da il için "Muğla".
  String get metin => ilMi ? ad : '$ad, $il';
  double get merkezLat => (minLat + maxLat) / 2;
  double get merkezLon => (minLon + maxLon) / 2;
}

class _Ilce {
  _Ilce(this.il, this.ilce, this.halkalar)
      : minLat = halkalar.expand((h) => [for (var i = 0; i < h.length; i += 2) h[i]]).reduce((a, b) => a < b ? a : b),
        maxLat = halkalar.expand((h) => [for (var i = 0; i < h.length; i += 2) h[i]]).reduce((a, b) => a > b ? a : b),
        minLon = halkalar.expand((h) => [for (var i = 1; i < h.length; i += 2) h[i]]).reduce((a, b) => a < b ? a : b),
        maxLon = halkalar.expand((h) => [for (var i = 1; i < h.length; i += 2) h[i]]).reduce((a, b) => a > b ? a : b);
  final String il;
  final String ilce;

  /// Her halka: [enlem, boylam, enlem, boylam, ...] (değer = derece * olcek).
  final List<List<double>> halkalar;
  final double minLat, maxLat, minLon, maxLon;
}

/// Sadeleştirilmiş ilçe sınırlarıyla "bu nokta hangi ilçede" sorusunu çevrimdışı yanıtlar.
/// Sınırlar yaklaşık ~200 m sadeleştirildiği için ilçe sınırına çok yakın noktalarda yanılabilir.
/// Veri: © OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0).
class IlceVeri {
  IlceVeri._(this._olcek, this._ilceler);
  final double _olcek;
  final List<_Ilce> _ilceler;

  static IlceVeri coz(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final olcek = (m['olcek'] as num).toDouble();
    final liste = <_Ilce>[];
    for (final e in m['ilceler'] as List) {
      final halkalar = [
        for (final h in e['p'] as List) [for (final v in h as List) (v as num).toDouble()],
      ];
      liste.add(_Ilce(e['il'] as String, e['ilce'] as String, halkalar));
    }
    return IlceVeri._(olcek, liste);
  }

  int get ilceSayisi => _ilceler.length;

  /// Bölgenin sınır halkaları: (il, ilçe, [(enlem, boylam), ...]).
  List<(String, String, List<(double, double)>)> halkalar([IlceYeri? yer]) => [
        for (final i in _ilceler)
          if (yer == null || (i.il == yer.il && i.ilce == yer.ilce))
            for (final h in i.halkalar)
              (i.il, i.ilce, [for (var k = 0; k < h.length; k += 2) (h[k] / _olcek, h[k + 1] / _olcek)]),
      ];

  List<YerSonuc>? _yerler;

  /// Tüm il ve ilçeler (il sınırı = o ilin ilçelerinin dış dikdörtgeni).
  List<YerSonuc> get yerler => _yerler ??= () {
        final iller = <String, List<double>>{};
        final liste = <YerSonuc>[];
        for (final i in _ilceler) {
          final a = i.minLat / _olcek, b = i.maxLat / _olcek, c = i.minLon / _olcek, d = i.maxLon / _olcek;
          liste.add(YerSonuc(i.ilce, i.il, false, a, b, c, d));
          final k = iller[i.il];
          if (k == null) {
            iller[i.il] = [a, b, c, d];
          } else {
            if (a < k[0]) k[0] = a;
            if (b > k[1]) k[1] = b;
            if (c < k[2]) k[2] = c;
            if (d > k[3]) k[3] = d;
          }
        }
        for (final e in iller.entries) {
          liste.add(YerSonuc(e.key, e.key, true, e.value[0], e.value[1], e.value[2], e.value[3]));
        }
        return liste;
      }();

  /// Yazıya göre il/ilçe önerisi: ada göre, başlayanlar önce; aynı ada sahip il en üstte.
  List<YerSonuc> ara(String yazi, {int sinir = 8}) {
    final k = trFold(yazi);
    if (k.isEmpty) return const [];
    final bas = <YerSonuc>[], icer = <YerSonuc>[];
    for (final y in yerler) {
      final n = trFold(y.ad);
      if (n.startsWith(k)) {
        bas.add(y);
      } else if (n.contains(k)) {
        icer.add(y);
      }
    }
    int sirala(YerSonuc a, YerSonuc b) {
      if (a.ilMi != b.ilMi) return a.ilMi ? -1 : 1;
      return a.ad.compareTo(b.ad);
    }
    bas.sort(sirala);
    icer.sort(sirala);
    return [...bas, ...icer].take(sinir).toList();
  }

  IlceYeri bul(double lat, double lon) {
    final y = lat * _olcek;
    final x = lon * _olcek;
    for (final i in _ilceler) {
      if (y < i.minLat || y > i.maxLat || x < i.minLon || x > i.maxLon) continue;
      for (final h in i.halkalar) {
        if (_icinde(h, y, x)) return IlceYeri(i.il, i.ilce);
      }
    }
    return IlceYeri(enYakinIl(lat, lon), null);
  }

  /// Işın atma (ray casting) yöntemi.
  static bool _icinde(List<double> h, double y, double x) {
    var icinde = false;
    final n = h.length ~/ 2;
    for (var a = 0, b = n - 1; a < n; b = a++) {
      final ya = h[a * 2], xa = h[a * 2 + 1];
      final yb = h[b * 2], xb = h[b * 2 + 1];
      if ((ya > y) != (yb > y) && x < (xb - xa) * (y - ya) / (yb - ya) + xa) {
        icinde = !icinde;
      }
    }
    return icinde;
  }
}
