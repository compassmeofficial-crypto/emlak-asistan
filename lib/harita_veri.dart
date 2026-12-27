import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'cevre_analizi.dart';
import 'gunluk.dart';

/// Kendi harita verimiz (OpenStreetMap'ten ayda bir ayıklanır, tool/harita_veri.py). Ülke 0,05
/// derecelik karelere bölünmüştür; dokunulan noktanın karesi çevresindeki 1 km'yi ve 10 km içindeki
/// kıyıyı da içerdiği için tek dosya yeter.
class HaritaVeri {
  static const kok = 'https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan/harita-veri/tr';

  /// Son açılan kareler (en çok 12); aynı mahallede yeniden indirilmez.
  static final _onbellek = <String, String>{};

  static String kare(double e, double b) => '${(e * 20 + 1e-9).floor()}/${(b * 20 + 1e-9).floor()}';

  /// Noktanın çevresi, Overpass cevabı biçiminde; ulaşılamazsa null.
  static Future<String?> cevre(double e, double b, {@visibleForTesting String? adres}) async {
    final k = kare(e, b);
    var ham = _onbellek[k];
    if (ham == null) {
      final (durum, metin) = await _indir('${adres ?? kok}/k/$k.json');
      if (durum == 200) {
        ham = metin;
      } else if (durum == 404 && (await _indir('${adres ?? kok}/bilgi.json')).$1 == 200) {
        // Veri yayında ama bu kare yok: çevrede kayıtlı yer de kıyı da yok (ıssız arazi, açık deniz).
        ham = '{"e":[],"n":[],"k":[]}';
      }
      if (ham == null) return null;
      _onbellek[k] = ham;
      while (_onbellek.length > 12) {
        _onbellek.remove(_onbellek.keys.first);
      }
    }
    return cevir(ham, e, b);
  }

  static Future<(int, String)> _indir(String adres) async {
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final sw = Stopwatch()..start();
    try {
      final yanit = await (await istemci.getUrl(Uri.parse(adres))).close().timeout(const Duration(seconds: 15));
      Gunluk.ag('GET', adres, sw, durum: yanit.statusCode);
      return (yanit.statusCode, await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 20)));
    } catch (e) {
      Gunluk.ag('GET', adres, sw, hata: e);
      return (0, '');
    } finally {
      istemci.close(force: true);
    }
  }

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
