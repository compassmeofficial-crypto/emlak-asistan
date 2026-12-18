import 'dart:convert';

import 'il_merkezleri.dart';

/// Bir noktanın bulunduğu ilçe ve il.
class IlceYeri {
  const IlceYeri(this.il, this.ilce);
  final String il;

  /// Nokta hiçbir ilçe sınırına düşmezse (deniz, sınır hatası) null; il en yakın il merkezinden gelir.
  final String? ilce;

  /// "Haymana, Ankara" ya da yalnızca "Ankara".
  String get metin => ilce == null ? il : '$ilce, $il';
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
