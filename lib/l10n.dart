import 'dart:convert';

import 'package:intl/intl.dart' show NumberFormat;
import 'dart:io' show File, Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'magaza.dart';

/// Uygulamanın desteklediği bir dil.
class DilBilgi {
  const DilBilgi(this.kod, this.yerelAd, this.ingilizceAd, {this.sagdanSola = false});

  /// ISO 639-1 dil kodu; JSON dosya adı ve intl yerel adı olarak kullanılır.
  final String kod;

  /// Dilin kendi yazısıyla adı (menüde bu görünür).
  final String yerelAd;

  /// Dilin İngilizce adı (menüde ikinci satır ve aramada kullanılır; çevrilmez).
  final String ingilizceAd;
  final bool sagdanSola;
}

/// Menüde gösterilen sıra. Türkçe kaynak dildir; diğerleri ondan çevrilir.
const kDiller = <DilBilgi>[
  DilBilgi('tr', 'Türkçe', 'Turkish'),
  DilBilgi('en', 'English', 'English'),
  DilBilgi('de', 'Deutsch', 'German'),
  DilBilgi('fr', 'Français', 'French'),
  DilBilgi('es', 'Español', 'Spanish'),
  DilBilgi('it', 'Italiano', 'Italian'),
  DilBilgi('pt', 'Português', 'Portuguese'),
  DilBilgi('ru', 'Русский', 'Russian'),
  DilBilgi('ar', 'العربية', 'Arabic', sagdanSola: true),
  DilBilgi('fa', 'فارسی', 'Persian', sagdanSola: true),
  DilBilgi('zh', '中文', 'Chinese (Simplified)'),
  DilBilgi('ja', '日本語', 'Japanese'),
  DilBilgi('ko', '한국어', 'Korean'),
  DilBilgi('hi', 'हिन्दी', 'Hindi'),
  DilBilgi('id', 'Bahasa Indonesia', 'Indonesian'),
  DilBilgi('nl', 'Nederlands', 'Dutch'),
  DilBilgi('pl', 'Polski', 'Polish'),
  DilBilgi('uk', 'Українська', 'Ukrainian'),
  DilBilgi('el', 'Ελληνικά', 'Greek'),
  DilBilgi('az', 'Azərbaycanca', 'Azerbaijani'),
];

/// Çeviri sistemi. Metinler `assets/l10n/<dil>.json` dosyalarındadır; anahtar bulunamazsa önce
/// Türkçe karşılığı, o da yoksa anahtarın kendisi gösterilir (ekranda boş yazı kalmaz).
class L extends ChangeNotifier {
  L._();

  /// Ekranların dinlediği tek örnek; dil değişince bildirir.
  static final L dil = L._();

  String _kod = 'tr';
  Map<String, String> _tr = const {};
  Map<String, String> _gecerli = const {};

  static String get kod => dil._kod;
  static bool get sagdanSola => bilgi(dil._kod).sagdanSola;
  static Locale get locale => Locale(dil._kod);
  static TextDirection get yon => sagdanSola ? TextDirection.rtl : TextDirection.ltr;

  /// intl (tarih, sayı) için yerel adı.
  static String get intlYerel => dil._pdfModu ? dil._pdfKod : dil._kod;

  /// Ondalık ayracı seçili dile göre olan sayı metni (ör. 12,5 / 12.5).
  static String sayi(num v, int hane) =>
      NumberFormat.decimalPatternDigits(locale: intlYerel, decimalDigits: hane).format(v);

  static final _numaraKalibi = RegExp(r'[+(]?\d[\d\s().\-]*\d');

  /// Sağdan sola dillerde harfler döner, numara dönmez: boşluklu ya da işaretli rakam grupları
  /// (0532 111 22 33) görünmez yön işaretleriyle soldan sağa kilitlenir. Öteki dillerde metin değişmez.
  /// Yalnızca gösterilen metin içindir; aranan ya da kaydedilen numarada kullanılmaz.
  static String numara(String t) => sagdanSola || bilgi(intlYerel).sagdanSola
      ? t.replaceAllMapped(_numaraKalibi, (m) => '\u2066${m[0]}\u2069')
      : t;

  static DilBilgi bilgi(String kod) =>
      kDiller.firstWhere((d) => d.kod == kod, orElse: () => kDiller.first);

  static bool destekliMi(String kod) => kDiller.any((d) => d.kod == kod);

  /// Cihaz dilini desteklenen bir dile eşler; desteklenmiyorsa İngilizce.
  static String cihazDili([ui.Locale? cihaz]) {
    final l = cihaz ?? ui.PlatformDispatcher.instance.locale;
    final kod = l.languageCode.toLowerCase();
    // Eski kodlar: İbranice değil ama Endonezce "in" ve Farsça için "fa" kullanılır.
    final eslesen = switch (kod) {
      'in' => 'id',
      _ => kod,
    };
    return destekliMi(eslesen) ? eslesen : 'en';
  }

  /// `{ad}` biçimindeki yer tutucuları [a] ile doldurur.
  static String t(String anahtar, [Map<String, Object?>? a]) {
    final metinler = dil._pdfModu ? dil._pdfMetin : dil._gecerli;
    // iPhone'da farklı olan metinler "_ios" ekiyle durur (ör. Google Play yerine App Store).
    var s = kApple ? metinler['${anahtar}_ios'] ?? dil._tr['${anahtar}_ios'] : null;
    s ??= metinler[anahtar] ?? dil._tr[anahtar];
    if (s == null) {
      assert(() {
        debugPrint('Çeviri anahtarı yok: $anahtar');
        return true;
      }());
      return anahtar;
    }
    if (a != null) {
      a.forEach((k, v) => s = s!.replaceAll('{$k}', '${v ?? ''}'));
    }
    return s!;
  }

  static Future<Map<String, String>> _oku(String kod) async {
    final ham = await rootBundle.loadString('assets/l10n/$kod.json');
    final m = json.decode(ham) as Map<String, dynamic>;
    return {for (final e in m.entries) e.key: e.value as String};
  }

  /// Uygulama açılırken çağrılır: kayıtlı dil, yoksa cihaz dili yüklenir.
  static Future<void> baslat() async {
    dil._tr = await _oku('tr');
    final kayitli = await _kayitliOku();
    final kod = kayitli != null && destekliMi(kayitli) ? kayitli : cihazDili();
    dil._kod = kod;
    dil._gecerli = kod == 'tr' ? dil._tr : await _oku(kod);
  }

  /// Dili değiştirir, kaydeder ve dinleyenleri uyarır.
  static Future<void> sec(String kod) async {
    if (!destekliMi(kod) || kod == dil._kod) return;
    if (dil._tr.isEmpty) dil._tr = await _oku('tr');
    dil._gecerli = kod == 'tr' ? dil._tr : await _oku(kod);
    dil._kod = kod;
    dil._pdfMetin = const {};
    await _kaydet(kod);
    dil.notifyListeners();
  }

  // --- PDF dili: uygulama dilinden bağımsız, paylaşırken seçilir ---
  bool _pdfModu = false;
  String _pdfKod = 'tr';
  Map<String, String> _pdfMetin = const {};

  /// PDF'te kullanılabilen diller: PDF yazı tipi (DejaVu) yalnızca Latin, Kiril ve Yunan
  /// alfabelerini içerir. Arapça, Farsça, Çince, Japonca, Korece ve Hintçe için yazı tipi eklenene
  /// kadar PDF bu dillerde üretilmez.
  static const pdfDilKodlari = [
    'tr', 'en', 'de', 'fr', 'es', 'it', 'pt', 'ru', 'pl', 'uk', 'el', 'nl', 'id', 'az',
  ];

  /// Müşteri sunumunda ayrıca Arapça, Farsça ve Çince de vardır. Sözleşme gibi öteki belgeler
  /// bu dillerde üretilmez.
  static const sunumDilKodlari = [...pdfDilKodlari, 'ar', 'fa', 'zh'];

  static String get pdfKod => dil._pdfKod;

  /// Büyük harfe çevirir; Türkçe ve Azericede "i" harfi "İ" olur ("KİRA", "KIRA" değil).
  static String buyuk(String s, {bool pdf = false}) =>
      (const ['tr', 'az'].contains(pdf ? dil._pdfKod : kod) ? s.replaceAll('i', 'İ') : s).toUpperCase();
  static String get pdfYerel => dil._pdfKod;
  static List<DilBilgi> get pdfDilleri => [
        for (final k in pdfDilKodlari) bilgi(k),
      ];

  static List<DilBilgi> get sunumDilleri => [
        for (final k in sunumDilKodlari) bilgi(k),
      ];

  /// Uygulama dilini PDF diline çevirir; PDF yazı tipi desteklemiyorsa İngilizce.
  static String pdfVarsayilan() => pdfDilKodlari.contains(dil._kod) ? dil._kod : 'en';

  /// Müşteri sunumu için varsayılan dil.
  static String sunumVarsayilan() => sunumDilKodlari.contains(dil._kod) ? dil._kod : 'en';

  /// PDF dilini yükler. Seçim yapılmadıysa uygulama dili kullanılır.
  static Future<void> pdfSec([String? kod]) async {
    final k = kod ?? pdfVarsayilan();
    if (!sunumDilKodlari.contains(k)) return;
    if (dil._tr.isEmpty) dil._tr = await _oku('tr');
    dil._pdfMetin = k == dil._kod ? dil._gecerli : (k == 'tr' ? dil._tr : await _oku(k));
    dil._pdfKod = k;
  }

  /// [f] çalışırken `L.t` ve tarih/sayı biçimleri PDF dilinde çalışır (PDF üretimi için).
  /// Önce [pdfSec] ile dil seçilmiş olmalıdır.
  static Future<T> pdfIcinCalistir<T>(Future<T> Function() f) async {
    dil._pdfModu = true;
    try {
      return await f();
    } finally {
      dil._pdfModu = false;
    }
  }

  /// PDF modundayken [f]'yi uygulama dilinde çalıştırır (ör. paylaşım penceresi açıkken
  /// arkadaki ekranlar PDF diline dönmesin).
  static Future<T> pdfDisinda<T>(Future<T> Function() f) async {
    final onceki = dil._pdfModu;
    dil._pdfModu = false;
    try {
      return await f();
    } finally {
      dil._pdfModu = onceki;
    }
  }

  /// [f] çalışırken `L.t` ve sayı/tarih biçimleri [kod] dilinde çalışır. PDF yazı tipi sınırı
  /// olmadığı için 20 dilin hepsinde kullanılabilir (WhatsApp metni gibi düz yazılar için).
  static Future<T> dildeCalistir<T>(String kod, Future<T> Function() f) async {
    if (!destekliMi(kod)) return f();
    if (dil._tr.isEmpty) dil._tr = await _oku('tr');
    final eskiMetin = dil._pdfMetin, eskiKod = dil._pdfKod;
    dil._pdfMetin = kod == dil._kod ? dil._gecerli : (kod == 'tr' ? dil._tr : await _oku(kod));
    dil._pdfKod = kod;
    try {
      return await pdfIcinCalistir(f);
    } finally {
      dil._pdfMetin = eskiMetin;
      dil._pdfKod = eskiKod;
    }
  }

  /// PDF içeriği için çeviri (seçili PDF dilinde).
  static String p(String anahtar, [Map<String, Object?>? a]) {
    var s = dil._pdfMetin[anahtar] ?? dil._tr[anahtar];
    if (s == null) return anahtar;
    if (a != null) {
      a.forEach((k, v) => s = s!.replaceAll('{$k}', '${v ?? ''}'));
    }
    return s!;
  }

  /// Testlerde çeviri dosyalarını doğrudan vermek için.
  @visibleForTesting
  static void sinamaYukle(String kod, Map<String, String> tr, Map<String, String> secili) {
    dil._tr = tr;
    dil._kod = kod;
    dil._gecerli = secili;
    dil._pdfKod = kod;
    dil._pdfMetin = secili;
  }

  /// Testlerde `assets/l10n/<kod>.json` dosyasını doğrudan okur (paket kökünden çalışılır).
  @visibleForTesting
  static void sinamaDosyadan([String kod = 'tr']) {
    Map<String, String> oku(String k) {
      final m = json.decode(File('assets/l10n/$k.json').readAsStringSync()) as Map<String, dynamic>;
      return {for (final e in m.entries) e.key: e.value as String};
    }

    final tr = oku('tr');
    sinamaYukle(kod, tr, kod == 'tr' ? tr : oku(kod));
  }

  static String? _bellek;

  static Future<File?> _dosya() async {
    if (kIsWeb) return null;
    try {
      final d = await getApplicationSupportDirectory();
      return File('${d.path}${Platform.pathSeparator}dil.txt');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _kayitliOku() async {
    if (_bellek != null) return _bellek;
    try {
      final f = await _dosya();
      if (f != null && await f.exists()) return (await f.readAsString()).trim();
    } catch (_) {}
    return null;
  }

  static Future<void> _kaydet(String kod) async {
    _bellek = kod;
    try {
      final f = await _dosya();
      if (f != null) await f.writeAsString(kod);
    } catch (_) {}
  }
}
