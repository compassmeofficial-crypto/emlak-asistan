import 'dart:convert';
import 'dart:io';

import 'ulke.dart';
import 'gunluk.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// Kira artışının yasal üst sınırı: TÜFE'nin 12 aylık ortalamalara göre değişimi (TBK 344).
/// Veri uygulamayla gelir; açılışta GitHub'daki güncel dosya indirilir (aylık iş akışı yeniler).
class Tufe {
  const Tufe({required this.ay, required this.oran});

  /// Verinin ait olduğu ay (yyyy-aa); oran bir sonraki ay yenilenen sözleşmelere uygulanır.
  final String ay;
  final double oran;

  static String _adres(String yol) =>
      'https://raw.githubusercontent.com/compassmeofficial-crypto/emlak-asistan/main/${yol}tufe.json';

  /// Ülke başına son veri (anahtar: veri klasörü).
  static final _sonlar = <String, Tufe?>{};
  static Tufe? get son => _sonlar[Ulke.yol];

  @visibleForTesting
  static Tufe? coz(String metin) {
    try {
      final j = jsonDecode(metin) as Map<String, dynamic>;
      final ay = j['ay'] as String?;
      final oran = (j['oran'] as num?)?.toDouble();
      if (ay == null || oran == null || oran <= 0) return null;
      return Tufe(ay: ay, oran: oran);
    } catch (_) {
      return null;
    }
  }

  /// Uygulamadaki ve telefondaki kayıttan yenisini okur, sonra internetten günceller.
  static final _sonIndirme = <String, DateTime>{};

  static Future<Tufe?> yukle() async {
    final yol = Ulke.yol;
    _sonlar[yol] ??= coz(await rootBundle.loadString('${yol}tufe.json'));
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return _sonlar[yol];
    // Veri ayda bir değişir; ekran her açıldığında indirmeye gerek yok, 30 dakikada bir yeter.
    final simdi = DateTime.now();
    final once = _sonIndirme[yol];
    if (once != null && simdi.difference(once) < const Duration(minutes: 30)) return _sonlar[yol];
    _sonIndirme[yol] = simdi;
    final adres = _adres(yol);
    File? f;
    try {
      f = File('${(await getApplicationSupportDirectory()).path}/${yol.endsWith('es/') ? 'tufe_es' : 'tufe'}.json');
      if (await f.exists()) {
        final y = coz(await f.readAsString());
        if (y != null && (_sonlar[yol] == null || y.ay.compareTo(_sonlar[yol]!.ay) > 0)) _sonlar[yol] = y;
      }
    } catch (_) {}
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    final sw = Stopwatch()..start();
    try {
      final yanit = await (await istemci.getUrl(Uri.parse(adres))).close().timeout(const Duration(seconds: 8));
      Gunluk.ag('GET', adres, sw, durum: yanit.statusCode);
      if (yanit.statusCode == 200) {
        final metin = await yanit.transform(utf8.decoder).join();
        final y = coz(metin);
        if (y != null && (_sonlar[yol] == null || y.ay.compareTo(_sonlar[yol]!.ay) >= 0)) {
          _sonlar[yol] = y;
          await f?.writeAsString(metin);
        }
      }
    } catch (e) {
      Gunluk.ag('GET', adres, sw, hata: e);
    } finally {
      istemci.close(force: true);
    }
    return _sonlar[yol];
  }
}
