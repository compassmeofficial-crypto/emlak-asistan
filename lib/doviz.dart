import 'dart:convert';
import 'dart:io';

import 'gunluk.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n.dart';
import 'models.dart';
import 'magaza.dart';

/// Yabancı alıcı modu: fiyatın döviz karşılığı ve yatırımla vatandaşlık uygunluğu.
/// Anlık kurlar Truncgil Finans'tan doğrudan TL olarak alınır; ulaşılamazsa TCMB günlük kurları
/// kullanılır. Hepsi anahtarsızdır, son kurlar telefonda saklanır.
class Doviz {
  static const kurAdresi = 'https://www.tcmb.gov.tr/kurlar/today.xml';

  /// Anlık kurlar (TL karşılığı, serbest piyasa). Önce v4, olmazsa eski biçim denenir.
  static const anlikAdresleri = [
    'https://finans.truncgil.com/v4/today.json',
    'https://finans.truncgil.com/today.json',
  ];

  /// TCMB'ye de ulaşılamazsa günlük yedek kaynak (anahtarsız).
  static const yedekAdres = 'https://open.er-api.com/v6/latest/USD';

  /// Kurlar her değiştiğinde artar; ekranlar bunu dinler.
  static final surum = ValueNotifier<int>(0);

  static DateTime? anlikZaman;
  static bool _cekiliyor = false;
  static DateTime? _sonGunlukDeneme;

  /// Seçilebilen para birimleri; TRY = yalnızca TL.
  static const birimler = ['TRY', 'USD', 'EUR', 'GBP', 'RUB'];
  static const simgeler = {'TRY': '₺', 'USD': '\$', 'EUR': '€', 'GBP': '£', 'RUB': '₽'};

  /// Kayan panelde gösterilen altınlar (Truncgil'den, 1 adet/gram kaç TL). Kur haritasında bu
  /// anahtarlarla durur; para birimi seçiminde yer almaz.
  static const altinlar = ['GRAM', 'CEYREK'];
  static const _altinAnahtarlari = {
    'GRAM': ['gram-altin', 'GRA', 'GRAMALTIN', 'gram_altin'],
    'CEYREK': ['ceyrek-altin', 'CEYREKALTIN', 'CEY', 'ceyrek_altin'],
  };
  static const _altinAdlari = {'GRAM': 'gram altın', 'CEYREK': 'çeyrek altın'};

  /// Yatırım yoluyla Türk vatandaşlığı için asgari gayrimenkul değeri (USD).
  static const vatandaslikEsigiUsd = 400000;

  /// 1 birim dövizin TL karşılığı (TCMB döviz satış).
  static Map<String, double> kurlar = {};

  /// Bir önceki anlık güncellemedeki kurlar.
  static Map<String, double> oncekiKurlar = {};

  /// Her kurun son değişim yönü (1 yükseldi, -1 düştü). Değer değişmedikçe korunur; oklar
  /// böylece sürekli görünür ve yanıp söner.
  static final yonler = <String, int>{};
  static String kurTarihi = '';

  /// Telefonda internet yok: bütün kaynaklar denendi ve hiçbir sunucuya ulaşılamadı. Bir kaynağın
  /// cevap vermemesi ya da hata döndürmesi internetsizlik sayılmaz.
  static bool internetYok = false;
  static bool _ulasildi = false, _baskaHata = false;

  /// Kurların en son alındığı kaynağın sitesi (paneline dokununca açılır).
  static String kaynakSitesi = 'https://finans.truncgil.com/';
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
      }
    } catch (_) {}
    surum.value++;
    await yenile();
  }

  /// İnternetten metin indirir; olmazsa null. Bazı sunucular tarayıcı dışı istekleri reddettiği için
  /// kimlik başlığı eklenir.
  static Future<String?> _getir(String adres) async {
    final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    final sw = Stopwatch()..start();
    try {
      final istek = await istemci.getUrl(Uri.parse(adres));
      istek.headers.set(HttpHeaders.userAgentHeader, kApple ? 'Mozilla/5.0 (iPhone) CompassPro' : 'Mozilla/5.0 (Linux; Android) CompassPro');
      final yanit = await istek.close().timeout(const Duration(seconds: 8));
      _ulasildi = true;
      internetYok = false;
      Gunluk.ag('GET', adres, sw, durum: yanit.statusCode);
      if (yanit.statusCode != 200) return null;
      return await yanit.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
    } catch (e) {
      if (e is! SocketException) _baskaHata = true;
      Gunluk.ag('GET', adres, sw, hata: e);
      return null;
    } finally {
      istemci.close(force: true);
    }
  }

  /// Anlık kurları Truncgil'den çeker; olmuyorsa TCMB günlük kuruna geçer. Ana karttaki kayan panel
  /// her tur başında bunu çağırır. Uygulama arka plandaysa istek atılmaz; hiçbiri olmazsa son kurlar kalır.
  static Future<void> yenile() async {
    // Testlerde ağa çıkılmaz (bekleyen zamanlayıcı bırakmasın).
    if (kIsWeb || _cekiliyor || Platform.environment.containsKey('FLUTTER_TEST')) return;
    final durum = WidgetsBinding.instance.lifecycleState;
    if (durum != null && durum != AppLifecycleState.resumed) return;
    _cekiliyor = true;
    _ulasildi = _baskaHata = false;
    try {
      var m = <String, double>{};
      for (final adres in anlikAdresleri) {
        final metin = await _getir(adres);
        if (metin != null) m = truncgilCoz(metin);
        if (m['USD'] != null) {
          kaynakSitesi = 'https://finans.truncgil.com/';
          break;
        }
      }
      if (m['USD'] != null) {
        if (anlikZaman != null) oncekiKurlar = Map.of(kurlar);
        for (final e in m.entries) {
          final eski = kurlar[e.key];
          if (eski != null && e.value != eski) yonler[e.key] = e.value > eski ? 1 : -1;
        }
        kurlar = {...kurlar, ...m};
        anlikZaman = DateTime.now();
        kurTarihi = L.t('doviz.anlik_kaynak', {
          'saat': '${anlikZaman!.hour.toString().padLeft(2, '0')}:${anlikZaman!.minute.toString().padLeft(2, '0')}:${anlikZaman!.second.toString().padLeft(2, '0')}',
        });
        try {
          await (await _dosya('kurlar.json'))?.writeAsString(jsonEncode({'tarih': kurTarihi, 'kurlar': kurlar}));
        } catch (_) {}
      } else if (gunlukGerek(DateTime.now(),
          kurVar: kurlar['USD'] != null, sonAnlik: anlikZaman, sonDeneme: _sonGunlukDeneme)) {
        await _indir();
        internetYok = !_ulasildi && !_baskaHata;
      }
    } finally {
      _cekiliyor = false;
      surum.value++;
    }
  }

  /// Anlık kaynak cevap vermediğinde günlük kur çekilsin mi: hiç kur yoksa dakikada bir, son anlık
  /// kur bir saatten eskiyse (ya da bu açılışta hiç alınamadıysa) saatte bir denenir.
  @visibleForTesting
  static bool gunlukGerek(DateTime simdi, {required bool kurVar, DateTime? sonAnlik, DateTime? sonDeneme}) {
    if (!kurVar) return sonDeneme == null || simdi.difference(sonDeneme) > const Duration(minutes: 1);
    bool eski(DateTime? t) => t == null || simdi.difference(t) > const Duration(hours: 1);
    return eski(sonAnlik) && eski(sonDeneme);
  }

  /// "1.234,56", "32,1234", "%0,12" ya da sayı biçimindeki değeri okur.
  static double? _sayi(Object? v) {
    if (v is num) return v.toDouble();
    if (v is! String) return null;
    var t = v.replaceAll(RegExp(r'[^0-9.,]'), '');
    if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(t);
  }

  /// Truncgil JSON'undan "1 birim kaç TL" (satış) haritası çıkarır; eski ve v4 biçimini tanır.
  @visibleForTesting
  static Map<String, double> truncgilCoz(String metin) {
    try {
      final j = jsonDecode(metin) as Map<String, dynamic>;
      final m = <String, double>{};
      for (final b in birimler.where((b) => b != 'TRY')) {
        final o = j[b];
        if (o is! Map) continue;
        final v = _sayi(o['Selling'] ?? o['Satış'] ?? o['satis'] ?? o['Buying'] ?? o['Alış']);
        if (v != null && v > 0) m[b] = v;
      }
      // Altın: önce bilinen anahtarlar, olmazsa "Name" alanı ("Gram Altın" gibi).
      for (final a in altinlar) {
        Object? o;
        for (final k in _altinAnahtarlari[a]!) {
          if (j[k] is Map) {
            o = j[k];
            break;
          }
        }
        o ??= j.values.whereType<Map>().where((v) => '${v['Name'] ?? ''}'.toLowerCase() == _altinAdlari[a]).firstOrNull;
        if (o is! Map) continue;
        final v = _sayi(o['Selling'] ?? o['Satış'] ?? o['satis'] ?? o['Buying'] ?? o['Alış']);
        if (v != null && v > 0) m[a] = v;
      }
      return m;
    } catch (_) {
      return {};
    }
  }

  /// Günlük kurlar (anlık kaynaklar yoksa): önce TCMB, olmazsa yedek kaynak.
  static Future<void> _indir() async {
    if (kIsWeb) return;
    _sonGunlukDeneme = DateTime.now();
    var m = <String, double>{};
    var tarih = '';
    final xml = await _getir(kurAdresi);
    if (xml != null) {
      final c = coz(xml);
      if (c.$1['USD'] != null) {
        m = c.$1;
        tarih = 'TCMB ${c.$2}';
        kaynakSitesi = 'https://www.tcmb.gov.tr/kurlar/today.xml';
      }
    }
    if (m.isEmpty) {
      final j = await _getir(yedekAdres);
      if (j != null) {
        m = yedekCoz(j);
        if (m.isNotEmpty) {
          tarih = 'ExchangeRate-API';
          kaynakSitesi = 'https://www.exchangerate-api.com/';
        }
      }
    }
    if (m['USD'] == null) return;
    kurlar = m;
    kurTarihi = tarih;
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

  /// Satılık mülk fiyatının gram altın karşılığı ("≈ 1.250 gram altın"); gram fiyatı yoksa null.
  static String? altinKarsilik(double tl) {
    final gram = kurlar['GRAM'];
    if (gram == null || gram <= 0 || tl <= 0) return null;
    final g = tl / gram;
    final v = g >= 1000 ? (g / 10).round() * 10 : g.round();
    return L.t('doviz.altin_karsilik', {'gram': NumberFormat.decimalPattern(L.intlYerel).format(v)});
  }

  /// "≈ $122.000" biçiminde döviz karşılığı; yabancı mod kapalıysa null. Büyük tutarlar bine,
  /// kira gibi küçük tutarlar 10'a yuvarlanır (15.000 TL kira "≈ $0" çıkmasın).
  static String? karsilik(double tl, {String? kod}) {
    final k = kod ?? secili;
    final kur = kurlar[k];
    if (k == 'TRY' || kur == null || tl <= 0) return null;
    final ham = tl / kur;
    final adim = ham >= 10000 ? 1000 : (ham >= 1000 ? 100 : 10);
    final v = (ham / adim).round() * adim;
    return L.t('doviz.yaklasik', {
      'tutar': NumberFormat.currency(locale: L.intlYerel, symbol: simgeler[k], decimalDigits: 0).format(v),
    });
  }

  /// Satılık bir yapının ilan fiyatı 400.000 USD eşiğini karşılıyorsa true (yalnızca yabancı modda
  /// gösterilir). Arsa ve tarla sayılmaz; vatandaşlığın diğer şartlarını uygulama bilemez.
  static bool vatandaslikEsiginde(Mulk m) {
    final usd = kurlar['USD'];
    return m.islem != 'kiralik' && m.yapili && usd != null && m.fiyat / usd >= vatandaslikEsigiUsd;
  }
}
