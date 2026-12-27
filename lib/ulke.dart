import 'package:intl/intl.dart' show NumberFormat;

import 'l10n.dart';

/// Verinin hangi ülkeden geleceği. Uygulama dili İspanyolca ise İspanya, öteki dillerde Türkiye.
class Ulke {
  static bool get ispanya => L.kod == 'es';

  /// Veri dosyalarının klasörü.
  static String get yol => ispanya ? 'assets/data/es/' : 'assets/data/';

  /// Kamu verisindeki tutar (kayıtların para biriminden bağımsız): İspanya'da €, Türkiye'de ₺.
  static String para(num v) =>
      NumberFormat.currency(locale: L.intlYerel, symbol: ispanya ? '€' : '₺', decimalDigits: 0).format(v);
}

/// Kullanıcının kendi kayıtlarının para birimi. Ülkeyle birlikte yalnızca hiç kayıt yokken değişir;
/// TL girilmiş bir fiyat dil değişince € diye okunmasın.
class Para {
  static bool euro = false;
  static String get simge => euro ? '€' : '₺';
  static String get kod => euro ? 'EUR' : 'TRY';
}
