import 'dart:convert';
import 'dart:io';

import 'ulke.dart';
import 'gunluk.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb, visibleForTesting;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n.dart';
import 'models.dart';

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
  static List<String> get birimler => Para.euro
      ? const ['EUR', 'USD', 'GBP', 'TRY', 'RUB']
      : const ['TRY', 'USD', 'EUR', 'GBP', 'RUB'];

  /// Kayan panelde ve piyasa sayfasında gösterilenler.
  static List<String> get panel => Para.euro
      ? const ['USD', 'GBP', 'TRY', 'RUB']
      : const ['USD', 'EUR', 'GBP', 'RUB', ...altinlar];

  /// Euro kayıtlarında kurun kaynağı: Avrupa Merkez Bankası (günlük, 1 € kaç birim).
  static const ecbAdresi = 'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml';
  static const ecbSitesi =
      'https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html';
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

  static bool get yabanciMod => secili != Para.kod && kurlar[secili] != null;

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

  static String get _secimDosyasi => Para.euro ? 'doviz_secim_eur.txt' : 'doviz_secim.txt';
  static String get _kurDosyasi => Para.euro ? 'kurlar_eur.json' : 'kurlar.json';

  /// Kayıtların para birimi değişince eski tabana göre tutulan kurlar atılır, yenileri çekilir.
  static Future<void> paraDegisti() {
    kurlar = {};
    oncekiKurlar = {};
    yonler.clear();
    kurTarihi = '';
    anlikZaman = _sonGunlukDeneme = null;
    secili = Para.kod;
    kaynakSitesi = Para.euro ? ecbSitesi : 'https://finans.truncgil.com/';
    return baslat();
  }

  /// ECB dosyasından "1 birim kaç €" haritası ve tarihi.
  @visibleForTesting
  static (Map<String, double>, String) ecbCoz(String xml) {
    final m = <String, double>{};
    for (final e in RegExp('''currency=['"]([A-Z]{3})['"] rate=['"]([0-9.]+)['"]''').allMatches(xml)) {
      final v = double.tryParse(e.group(2)!);
      if (v != null && v > 0 && birimler.contains(e.group(1))) m[e.group(1)!] = 1 / v;
    }
    return (m, RegExp('''time=['"]([0-9-]+)['"]''').firstMatch(xml)?.group(1) ?? '');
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
      final s = await _dosya(_secimDosyasi);
      if (s != null && await s.exists()) {
        final k = (await s.readAsString()).trim();
        if (birimler.contains(k)) secili = k;
      }
      final f = await _dosya(_kurDosyasi);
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
      istek.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Linux; Android) CompassPro');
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
    final euro = Para.euro;
    try {
      if (euro) {
        if (gunlukGerek(DateTime.now(), kurVar: kurlar['USD'] != null, sonDeneme: _sonGunlukDeneme)) {
          await _indirEuro();
          internetYok = !_ulasildi && !_baskaHata;
        }
        return;
      }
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
        if (Para.euro) return; // beklerken para birimi değişti
        kurlar = {...kurlar, ...m};
        anlikZaman = DateTime.now();
        kurTarihi = L.t('doviz.anlik_kaynak', {
          'saat': '${anlikZaman!.hour.toString().padLeft(2, '0')}:${anlikZaman!.minute.toString().padLeft(2, '0')}:${anlikZaman!.second.toString().padLeft(2, '0')}',
        });
        try {
          await (await _dosya(_kurDosyasi))?.writeAsString(jsonEncode({'tarih': kurTarihi, 'kurlar': kurlar}));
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

  /// Euro tabanlı günlük kurlar: önce ECB; rubleyi ve ECB'ye ulaşılamazsa hepsini yedek kaynak verir.
  static Future<void> _indirEuro() async {
    _sonGunlukDeneme = DateTime.now();
    var m = <String, double>{};
    var tarih = '';
    final xml = await _getir(ecbAdresi);
    if (xml != null) {
      final c = ecbCoz(xml);
      m = c.$1;
      if (m['USD'] != null) {
        tarih = 'BCE ${c.$2}';
        kaynakSitesi = ecbSitesi;
      }
    }
    final j = await _getir(yedekAdres);
    if (j != null) {
      final y = yedekCoz(j);
      if (y.isNotEmpty) {
        if (tarih.isEmpty) kaynakSitesi = 'https://www.exchangerate-api.com/';
        tarih = tarih.isEmpty ? 'ExchangeRate-API' : '$tarih · RUB: ExchangeRate-API';
        m = {...y, ...m};
      }
    }
    // İndirme sürerken para birimi değiştiyse sonuç yanlış tabana yazılmasın.
    if (m['USD'] == null || !Para.euro) return;
    kurlar = m;
    kurTarihi = tarih;
    try {
      await (await _dosya(_kurDosyasi))?.writeAsString(jsonEncode({'tarih': tarih, 'kurlar': m}));
    } catch (_) {}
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
    if (m['USD'] == null || Para.euro) return;
    kurlar = m;
    kurTarihi = tarih;
    try {
      await (await _dosya(_kurDosyasi))?.writeAsString(jsonEncode({'tarih': tarih, 'kurlar': m}));
    } catch (_) {}
  }

  /// Yedek kaynağın JSON'undan "1 birim kaç TL" haritası çıkarır.
  @visibleForTesting
  static Map<String, double> yedekCoz(String metin) {
    try {
      final j = jsonDecode(metin) as Map<String, dynamic>;
      final r = (j['rates'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));
      final tl = r[Para.kod];
      if (tl == null || tl <= 0) return {};
      return {
        for (final b in birimler)
          if (b != Para.kod && (r[b] ?? 0) > 0) b: tl / r[b]!,
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> sec(String kod) async {
    if (!birimler.contains(kod)) return;
    secili = kod;
    try {
      await (await _dosya(_secimDosyasi))?.writeAsString(kod);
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
    if (k == Para.kod || kur == null || tl <= 0) return null;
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
    return !Para.euro && m.islem != 'kiralik' && m.yapili && usd != null && m.fiyat / usd >= vatandaslikEsigiUsd;
  }
}
