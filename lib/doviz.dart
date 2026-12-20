import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n.dart';

/// Yabancı alıcı modu: fiyatın döviz karşılığı ve yatırımla vatandaşlık uygunluğu.
/// Kurlar TCMB'nin herkese açık günlük kur dosyasından alınır (anahtar gerekmez) ve telefonda saklanır.
class Doviz {
  static const kurAdresi = 'https://www.tcmb.gov.tr/kurlar/today.xml';

  /// Anlık dolar/TL: Binance'in herkese açık piyasa verisi (USDT/TRY, anahtar gerekmez).
  /// Kripto paritesidir; piyasa kurundan biraz sapabilir, bu yüzden "yaklaşık" yazılır.
  static const anlikAdresleri = [
    'https://data-api.binance.vision/api/v3/ticker/price?symbol=USDTTRY',
    'https://api.binance.com/api/v3/ticker/price?symbol=USDTTRY',
  ];

  /// Uygulama açıkken anlık kur bu aralıkla yenilenir.
  static const yenilemeAraligi = Duration(seconds: 3);

  /// Kurlar her değiştiğinde artar; ekranlar bunu dinler.
  static final surum = ValueNotifier<int>(0);

  /// TCMB günlük kurları (çapraz kur için); anlık dolar gelince diğerleri bu oranla ölçeklenir.
  static Map<String, double> _tcmb = {};
  static DateTime? anlikZaman;
  static Timer? _zamanlayici;
  static bool _cekiliyor = false;

  /// Seçilebilen para birimleri; TRY = yalnızca TL.
  static const birimler = ['TRY', 'USD', 'EUR', 'GBP', 'RUB'];
  static const simgeler = {'TRY': '₺', 'USD': '\$', 'EUR': '€', 'GBP': '£', 'RUB': '₽'};

  /// Yatırım yoluyla Türk vatandaşlığı için asgari gayrimenkul değeri (USD).
  static const vatandaslikEsigiUsd = 400000;

  /// 1 birim dövizin TL karşılığı (TCMB döviz satış).
  static Map<String, double> kurlar = {};
  static String kurTarihi = '';
  static String secili = 'TRY';

  static bool get yabanciMod => secili != 'TRY' && kurlar[secili] != null;

  /// TCMB today.xml içeriğinden kurları çıkarır (Unit 100 olan birimler bölünür).
  @visibleForTesting
  static (Map<String, double>, String) coz(String xml) {
    final tarih = RegExp(r'Tarih="([^"]+)"').firstMatch(xml)?.group(1) ?? '';
    final m = <String, double>{};
    for (final b in RegExp(r'<Currency[^>]*Kod="([A-Z]{3})"[^>]*>(.*?)</Currency>', dotAll: true).allMatches(xml)) {
      final ic = b.group(2)!;
      final birim = double.tryParse(RegExp(r'<Unit>\s*([\d.]+)\s*</Unit>').firstMatch(ic)?.group(1) ?? '1') ?? 1;
      final satis = double.tryParse(RegExp(r'<ForexSelling>\s*([\d.]+)\s*</ForexSelling>').firstMatch(ic)?.group(1) ?? '');
      if (satis != null && satis > 0 && birim > 0) m[b.group(1)!] = satis / birim;
    }
    return (m, tarih);
  }

  static Future<File?> _dosya(String ad) async {
    if (kIsWeb) return null;
    try {
      return File('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}$ad');
    } catch (_) {
      return null;
    }
  }

  /// Seçimi ve kayıtlı kurları okur, sonra güncel kurları indirmeyi dener.
  static Future<void> baslat() async {
    try {
      final s = await _dosya('doviz_secim.txt');
      if (s != null && await s.exists()) {
        final k = (await s.readAsString()).trim();
        if (birimler.contains(k)) secili = k;
      }
      final f = await _dosya('kurlar.json');
      if (f != null && await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        kurlar = (j['kurlar'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
        kurTarihi = 'TCMB ${(j['tarih'] ?? '') as String}';
        _tcmb = Map.of(kurlar);
      }
    } catch (_) {}
    await _indir();
    surum.value++;
    await _anlikYenile();
    _zamanlayici ??= Timer.periodic(yenilemeAraligi, (_) => _anlikYenile());
  }

  /// Anlık dolar/TL'yi çeker; EUR, GBP, RUB TCMB çapraz oranıyla ölçeklenir.
  /// Uygulama arka plandaysa istek atılmaz; hata olursa son kurlar kalır.
  static Future<void> _anlikYenile() async {
    if (kIsWeb || _tcmb['USD'] == null) return;
    final durum = WidgetsBinding.instance.lifecycleState;
    if (durum != null && durum != AppLifecycleState.resumed) return;
    if (_cekiliyor) return; // önceki istek bitmeden yenisi atılmaz
    _cekiliyor = true;
    try {
    for (final adres in anlikAdresleri) {
      final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      try {
        final istek = await istemci.getUrl(Uri.parse(adres));
        final yanit = await istek.close().timeout(const Duration(seconds: 8));
        if (yanit.statusCode != 200) continue;
        final j = jsonDecode(await yanit.transform(utf8.decoder).join()) as Map<String, dynamic>;
        final usd = double.tryParse('${j['price']}');
        if (usd == null || usd <= 0) continue;
        kurlar = anlikKurlar(_tcmb, usd);
        anlikZaman = DateTime.now();
        kurTarihi = L.t('doviz.anlik_kaynak', {
          'saat': '${anlikZaman!.hour.toString().padLeft(2, '0')}:${anlikZaman!.minute.toString().padLeft(2, '0')}:${anlikZaman!.second.toString().padLeft(2, '0')}',
        });
        surum.value++;
        return;
      } catch (_) {
        // Sıradaki adres denenir.
      } finally {
        istemci.close(force: true);
      }
    }
    } finally {
      _cekiliyor = false;
    }
  }

  /// TCMB kurlarını anlık dolar kuruna göre ölçekler (EUR/USD gibi çapraz oranlar TCMB'den).
  @visibleForTesting
  static Map<String, double> anlikKurlar(Map<String, double> tcmb, double anlikUsd) {
    final tcmbUsd = tcmb['USD']!;
    return {for (final e in tcmb.entries) e.key: e.value / tcmbUsd * anlikUsd};
  }

  static Future<void> _indir() async {
    if (kIsWeb) return;
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final istek = await istemci.getUrl(Uri.parse(kurAdresi));
      final yanit = await istek.close().timeout(const Duration(seconds: 15));
      if (yanit.statusCode != 200) return;
      final (m, tarih) = coz(await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 15)));
      if (m['USD'] == null) return;
      kurlar = m;
      kurTarihi = 'TCMB $tarih';
      _tcmb = Map.of(m);
      await (await _dosya('kurlar.json'))?.writeAsString(jsonEncode({'tarih': tarih, 'kurlar': m}));
    } catch (_) {
      // İnternet yoksa son kayıtlı kurlar kullanılır.
    } finally {
      istemci.close(force: true);
    }
  }

  static Future<void> sec(String kod) async {
    if (!birimler.contains(kod)) return;
    secili = kod;
    try {
      await (await _dosya('doviz_secim.txt'))?.writeAsString(kod);
    } catch (_) {}
  }

  /// "≈ $122.000" biçiminde döviz karşılığı (bine yuvarlanır); yabancı mod kapalıysa null.
  static String? karsilik(double tl, {String? kod}) {
    final k = kod ?? secili;
    final kur = kurlar[k];
    if (k == 'TRY' || kur == null || tl <= 0) return null;
    final v = (tl / kur / 1000).round() * 1000;
    return L.t('doviz.yaklasik', {
      'tutar': NumberFormat.currency(locale: L.intlYerel, symbol: simgeler[k], decimalDigits: 0).format(v),
    });
  }

  /// Satılık ve değeri en az 400.000 USD ise true (yalnızca yabancı modda gösterilir).
  static bool vatandasligaUygun(double tl, String islem) {
    final usd = kurlar['USD'];
    return islem != 'kiralik' && usd != null && tl / usd >= vatandaslikEsigiUsd;
  }
}
