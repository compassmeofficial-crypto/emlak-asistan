import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'gunluk.dart';
import 'harita_onbellek.dart';
import 'harita_veri.dart';

/// Noktanın mahallesi, arazisi ve yakınındaki dikkat edilecek yerler. Kendi verimizden okunur:
/// arazi-veri (Copernicus yükseklik modeli, tool/arazi_veri.py) ve cevre-veri (OpenStreetMap, tool/cevre_veri.py).
class YerBilgisi {
  const YerBilgisi({this.mahalle, this.rakim, this.egim, this.gorus, this.gorus5, this.dikkat = const []});
  final String? mahalle;

  /// Metre; yüzde.
  final int? rakim, egim;

  /// Denizin göründüğü yön sayısı (72 yönden), 2. ve 5. kattan; deniz üstünde ve bilinmeyende null.
  final int? gorus, gorus5;

  /// (tür, uzaklık m), yakından uzağa. 0: içinde.
  final List<(String, double)> dikkat;

  bool get bos => mahalle == null && rakim == null && dikkat.isEmpty;

  /// Tür ve gösterileceği en uzak mesafe (m).
  static const sinirlar = {
    'anayol': 300.0, 'demiryolu': 500.0, 'sanayi': 1000.0, 'ocak': 1000.0, 'copluk': 1000.0, 'mezarlik': 500.0,
    // Yalnızca nokta alanın içindeyse yazılır.
    'koruma': 0.0,
  };

  /// Bir cepheden en çok yarım daire (36 yön) görünür: dörtte 2,5'i yüksek (3), dörtte biri orta (2), azı az (1), hiçi 0.
  static int manzaraBasamagi(int yon) => yon >= 23 ? 3 : yon >= 9 ? 2 : yon > 0 ? 1 : 0;
  static String? _ad(int? yon) => yon == null ? null : const ['yok', 'az', 'orta', 'yuksek'][manzaraBasamagi(yon)];

  /// Manzara ihtimali: 'yuksek', 'orta', 'az' ya da 'yok'.
  String? get manzara => _ad(gorus);
  String? get manzara5 => _ad(gorus5);

  static const kok = 'https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan';

  /// Ulaşılamayan bölüm boş kalır; karne yine gösterilir.
  static Future<YerBilgisi> getir(double e, double b, {@visibleForTesting String? adres}) async {
    final k = HaritaVeri.kare(e, b);
    final (arazi, cevre, deniz) = await (
      HaritaOnbellek.genel.indir('${adres ?? kok}/arazi-veri/tr/k/$k.bin.gz'),
      indir('${adres ?? kok}/cevre-veri/tr/k/$k.json'),
      HaritaOnbellek.genel.indir('${adres ?? kok}/arazi-veri/tr/p/g/0/${(e * 5 + 1e-6).floor()}/${(b * 5 + 1e-6).floor()}.gz'),
    ).wait;
    return coz(arazi.$2, cevre.$2, e, b, deniz: deniz.$1 == 404 ? const [] : deniz.$2);
  }

  /// (HTTP durumu, içerik); ulaşılamazsa durum 0.
  static Future<(int, Uint8List?)> indir(String adres) async {
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final sw = Stopwatch()..start();
    try {
      final yanit = await (await istemci.getUrl(Uri.parse(adres))).close().timeout(const Duration(seconds: 15));
      Gunluk.ag('GET', adres, sw, durum: yanit.statusCode);
      if (yanit.statusCode != 200) return (yanit.statusCode, null);
      final b = BytesBuilder(copy: false);
      await yanit.forEach(b.add).timeout(const Duration(seconds: 20));
      return (200, b.takeBytes());
    } catch (e) {
      Gunluk.ag('GET', adres, sw, hata: e);
      return (0, null);
    } finally {
      istemci.close(force: true);
    }
  }

  @visibleForTesting
  /// [deniz]: tool/manzara.py karesi; boşsa deniz hiç görünmüyor.
  static YerBilgisi coz(List<int>? arazi, List<int>? cevre, double e, double b, {List<int>? deniz}) {
    int? rakim, egim, gorus, gorus5;
    if (arazi != null) {
      try {
        final p = gzip.decode(arazi);
        // Altı katman, 60 x 60 hücre; satır 0 güney, sütun 0 batı.
        const n = 60, kat = n * n;
        final s = (e * 1200 + 1e-6).floor() % n, x = (b * 1200 + 1e-6).floor() % n;
        var r = 0;
        for (var i = 0; i <= x; i++) {
          r += p[s * n + i] | (p[kat + s * n + i] << 8);
        }
        r &= 0xFFFF;
        final g = p[3 * kat + s * n + x];
        if (g != 255) {
          rakim = r >= 0x8000 ? r - 0x10000 : r;
          egim = p[2 * kat + s * n + x];
          if (deniz != null) {
            const m = 240;
            final d = deniz.isEmpty ? null : gzip.decode(deniz), o = (e * 1200 + 1e-6).floor() % m * m + (b * 1200 + 1e-6).floor() % m;
            gorus = d?[o] ?? 0;
            gorus5 = d?[m * m + o] ?? 0;
          }
        }
      } catch (x) {
        Gunluk.yaz('ARAZİ VERİSİ okunamadı: $x');
      }
    }
    String? mahalle;
    final dikkat = <(String, double)>[];
    if (cevre != null) {
      try {
        final j = jsonDecode(utf8.decode(cevre)) as Map<String, dynamic>;
        for (final m in j['mahalle'] as List? ?? const []) {
          if (_uzaklik((m as List).sublist(1), e, b, alan: true) == 0) mahalle = '${m[0]}'.trim();
        }
        if (mahalle != null && mahalle.isEmpty) mahalle = null;
        for (final s in sinirlar.entries) {
          double? en;
          for (final l in j[s.key] as List? ?? const []) {
            final d = _uzaklik(s.key == 'anayol' ? (l as List).sublist(1) : l as List, e, b,
                alan: s.key != 'anayol' && s.key != 'demiryolu');
            if (d != null && (en == null || d < en)) en = d;
          }
          if (en != null && en <= s.value) dikkat.add((s.key, en));
        }
        dikkat.sort((a, c) => a.$2.compareTo(c.$2));
      } catch (x) {
        Gunluk.yaz('ÇEVRE VERİSİ okunamadı: $x');
      }
    }
    return YerBilgisi(mahalle: mahalle, rakim: rakim, egim: egim, gorus: gorus, gorus5: gorus5, dikkat: dikkat);
  }

  /// Çizgiye uzaklık (m); [alan] ise halkanın içi 0 sayılır. [l]: enlem, boylam, enlem, ... (1e-5 derece).
  static double? _uzaklik(List l, double e, double b, {required bool alan}) {
    final kx = 111320 * math.cos(e * math.pi / 180) / 1e5, ky = 110574 / 1e5;
    double? en;
    var ic = false;
    double? ox, oy;
    for (var i = 0; i + 1 < l.length; i += 2) {
      final x = ((l[i + 1] as num) - b * 1e5) * kx, y = ((l[i] as num) - e * 1e5) * ky;
      if (ox != null && oy != null) {
        final dx = x - ox, dy = y - oy, boy2 = dx * dx + dy * dy;
        final t = boy2 == 0 ? 0.0 : (-(ox * dx + oy * dy) / boy2).clamp(0.0, 1.0);
        final d = math.sqrt(math.pow(ox + t * dx, 2) + math.pow(oy + t * dy, 2));
        if (en == null || d < en) en = d;
        if ((oy > 0) != (y > 0) && ox - oy * dx / dy > 0) ic = !ic;
      }
      ox = x;
      oy = y;
    }
    return alan && ic ? 0 : en;
  }
}
