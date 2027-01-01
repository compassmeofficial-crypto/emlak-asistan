import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'cevre_analizi.dart';
import 'gunluk.dart';
import 'harita_onbellek.dart';

/// Kendi harita verimiz (OpenStreetMap'ten ayda bir ayıklanır, tool/harita_veri.py). Ülke 0,05
/// derecelik karelere bölünmüştür; dokunulan noktanın karesi çevresindeki 1 km'yi ve 10 km içindeki
/// kıyıyı da içerdiği için tek dosya yeter.
class HaritaVeri {
  /// Son açılan kareler (en çok 12); aynı mahallede yeniden indirilmez.
  static final _onbellek = <String, String>{};

  static String kare(double e, double b) => '${(e * 20 + 1e-9).floor()}/${(b * 20 + 1e-9).floor()}';

  /// Karenin, [n] x [n] karelik paketi (tool/veri_paket.py).
  static String paket(String kare, int n) => '${kare.split('/').map((x) => (int.parse(x) / n).floor()).join('/')}.p';

  /// Noktanın çevresi, Overpass cevabı biçiminde; ulaşılamazsa null.
  static Future<String?> cevre(double e, double b) async {
    final k = kare(e, b);
    var ham = _onbellek[k];
    if (ham == null) {
      final (durum, v) = await HaritaOnbellek.veri.al('h/${paket(k, 2)}', k);
      // Veri yayında ama bu kare yok: çevrede kayıtlı yer de kıyı da yok (ıssız arazi, açık deniz).
      if (durum == 404) ham = '{"e":[],"n":[],"k":[]}';
      if (v != null) {
        try {
          ham = utf8.decode(gzip.decode(v));
        } catch (x) {
          Gunluk.yaz('HARİTA VERİSİ açılamadı: $x');
        }
      }
      if (ham == null) return null;
      _onbellek[k] = ham;
      while (_onbellek.length > 12) {
        _onbellek.remove(_onbellek.keys.first);
      }
    }
    return cevir(ham, e, b);
  }

  @visibleForTesting
  static void unut() => _onbellek.clear();

  @visibleForTesting
  static String? cevir(String ham, double e, double b) {
    try {
      final j = jsonDecode(ham) as Map<String, dynamic>;
      final etiket = [for (final t in j['e'] as List) (t as String).split('=')];
      final kb = math.cos(e * math.pi / 180);
      final out = <Map<String, Object>>[];
      for (final n in j['n'] as List) {
        final la = (n[2] as num) / 1e5, lo = (n[3] as num) / 1e5;
        // Önce ucuz eleme, sonra gerçek uzaklık.
        if ((la - e).abs() > 0.0095 || (lo - b).abs() * kb > 0.0095) continue;
        if (CevreAnalizi.mesafe(e, b, la, lo) > CevreAnalizi.yaricap) continue;
        out.add({
          'lat': la,
          'lon': lo,
          'tags': {
            for (final i in n[0] as List) etiket[i as int][0]: etiket[i][1],
            if ('${n[1]}'.isNotEmpty) 'name': n[1],
          },
        });
      }
      for (final c in j['k'] as List) {
        out.add({
          'tags': {'natural': 'coastline'},
          'geometry': [
            for (var i = 0; i + 1 < (c as List).length; i += 2)
              {'lat': (c[i] as num) / 1e5, 'lon': (c[i + 1] as num) / 1e5},
          ],
        });
      }
      return jsonEncode({'elements': out});
    } catch (x) {
      Gunluk.yaz('HARİTA VERİSİ okunamadı: $x');
      return null;
    }
  }
}
