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

  /// TCMB'ye ulaşılamazsa çapraz kurlar için yedek kaynak (günlük, anahtarsız).
  static const yedekAdres = 'https://open.er-api.com/v6/latest/USD';

  /// Kurlar her değiştiğinde artar; ekranlar bunu dinler.
  static final surum = ValueNotifier<int>(0);

  /// TCMB günlük kurları (çapraz kur için); anlık dolar gelince diğerleri bu oranla ölçeklenir.
  static Map<String, double> _tcmb = {};
  static DateTime? anlikZaman;
  static bool _cekiliyor = false;
  static DateTime? _sonCaprazDeneme;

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
        kurTarihi = (j['tarih'] ?? '') as String;
        _tcmb = Map.of(kurlar);
      }
    } catch (_) {}
    surum.value++;
    await _indir();
    surum.value++;
    await yenile();
  }

  /// İnternetten metin indirir; olmazsa null. Bazı sunucular tarayıcı dışı istekleri reddettiği için
  /// kimlik başlığı eklenir.
  static Future<String?> _getir(String adres) async {
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final istek = await istemci.getUrl(Uri.parse(adres));
      istek.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Linux; Android) CompassPro');
      final yanit = await istek.close().timeout(const Duration(seconds: 8));
      if (yanit.statusCode != 200) return null;
      return await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    } finally {
      istemci.close(force: true);
    }
  }

  /// Anlık dolar/TL'yi çeker; EUR, GBP, RUB çapraz oranla ölçeklenir. Ana karttaki kayan panel
  /// her tur başında bunu çağırır. Uygulama arka plandaysa istek atılmaz; hata olursa son kurlar kalır.
  static Future<void> yenile() async {
    if (kIsWeb || _cekiliyor) return;
    final durum = WidgetsBinding.instance.lifecycleState;
    if (durum != null && durum != AppLifecycleState.resumed) return;
    _cekiliyor = true;
    try {
      // Çapraz kurlar hiç alınamadıysa dakikada bir yeniden denenir.
      final simdi = DateTime.now();
      if (_tcmb['USD'] == null &&
          (_sonCaprazDeneme == null || simdi.difference(_sonCaprazDeneme!) > const Duration(minutes: 1))) {
        await _indir();
      }
      for (final adres in anlikAdresleri) {
        final metin = await _getir(adres);
        if (metin == null) continue;
        try {
          final usd = double.tryParse('${(jsonDecode(metin) as Map)['price']}');
          if (usd == null || usd <= 0) continue;
          kurlar = _tcmb['USD'] == null ? {'USD': usd} : anlikKurlar(_tcmb, usd);
          anlikZaman = DateTime.now();
          kurTarihi = L.t('doviz.anlik_kaynak', {
            'saat': '${anlikZaman!.hour.toString().padLeft(2, '0')}:${anlikZaman!.minute.toString().padLeft(2, '0')}:${anlikZaman!.second.toString().padLeft(2, '0')}',
          });
          break;
        } catch (_) {}
      }
    } finally {
      _cekiliyor = false;
      surum.value++;
    }
  }

  /// TCMB kurlarını anlık dolar kuruna göre ölçekler (EUR/USD gibi çapraz oranlar TCMB'den).
  @visibleForTesting
  static Map<String, double> anlikKurlar(Map<String, double> tcmb, double anlikUsd) {
    final tcmbUsd = tcmb['USD']!;
    return {for (final e in tcmb.entries) e.key: e.value / tcmbUsd * anlikUsd};
  }

  /// Günlük çapraz kurlar: önce TCMB, olmazsa yedek kaynak.
  static Future<void> _indir() async {
    if (kIsWeb) return;
    _sonCaprazDeneme = DateTime.now();
    var m = <String, double>{};
    var tarih = '';
    final xml = await _getir(kurAdresi);
    if (xml != null) {
      final c = coz(xml);
      if (c.$1['USD'] != null) {
        m = c.$1;
        tarih = 'TCMB ${c.$2}';
      }
    }
    if (m.isEmpty) {
      final j = await _getir(yedekAdres);
      if (j != null) {
        m = yedekCoz(j);
        if (m.isNotEmpty) tarih = 'ExchangeRate-API';
      }
    }
    if (m['USD'] == null) return;
    kurlar = m;
    kurTarihi = tarih;
    _tcmb = Map.of(m);
    try {
      await (await _dosya('kurlar.json'))?.writeAsString(jsonEncode({'tarih': tarih, 'kurlar': m}));
    } catch (_) {}
  }

  /// Yedek kaynağın JSON'undan "1 birim kaç TL" haritası çıkarır.
  @visibleForTesting
  static Map<String, double> yedekCoz(String metin) {
    try {
      final j = jsonDecode(metin) as Map<String, dynamic>;
      final r = (j['rates'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
      final tl = r['TRY'];
      if (tl == null || tl <= 0) return {};
      return {
        for (final b in birimler)
          if (b != 'TRY' && (r[b] ?? 0) > 0) b: tl / r[b]!,
      };
    } catch (_) {
      return {};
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
