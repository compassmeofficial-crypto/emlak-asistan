import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'l10n.dart';
import 'widgets.dart' show latinRakam;

/// Para tutarı ve m² okur. Hangi dilde yazıldığına bakmadan "25,000", "25.000", "1,500,000",
/// "1250.50", "1.250,50" ve "15,00,000" biçimlerini tanır. Tek ayraçtan sonra üç hane varsa binlik,
/// bir ya da iki hane varsa kuruş sayılır (yüzde ve oran alanlarında kullanılmaz; bkz. parseNum).
double? tutarOku(String girdi) {
  final s = latinRakam(girdi).replaceAll(RegExp(r"[\s'’₺€]|TL|TRY|EUR", caseSensitive: false), '');
  if (!RegExp(r'^\d[\d.,]*$').hasMatch(s)) return null;
  final son = s.lastIndexOf(RegExp('[.,]'));
  if (son < 0) return double.tryParse(s);
  final ayrac = s[son];
  final adet = ayrac.allMatches(s).length;
  final iki = s.contains(ayrac == '.' ? ',' : '.');
  final kesir = s.length - son - 1;
  final ondalik = adet == 1 && (iki || kesir != 3 || RegExp(r'^0+[.,]').hasMatch(s));
  final tam = ondalik ? s.substring(0, son) : s;
  // Binlik kümeler: ilk küme 1-3, aradakiler 2 (Hint) ya da 3, sonuncu 3 hane; ayraç tek tür.
  if (tam.contains(RegExp('[.,]')) &&
      !RegExp(r'^\d{1,3}(?:([.,])(?:\d{2,3}\1)*\d{3})$').hasMatch(tam)) {
    return null;
  }
  return double.tryParse('${tam.replaceAll(RegExp('[.,]'), '')}${ondalik ? '.${s.substring(son + 1)}' : ''}');
}

/// Tutarı alana yazılacak biçimde verir: "1.500.000", kuruş varsa "1.250,50".
String tutarYaz(num v) {
  final kurus = (v * 100).round() % 100;
  return _bicimle('${v.abs() < 1e15 ? (kurus == 0 ? v.round() : v.truncate()) : v.round()}',
      kurus == 0 ? null : kurus.toString().padLeft(2, '0'));
}

String get _ondalikAyrac => NumberFormat.decimalPattern(L.intlYerel).symbols.DECIMAL_SEP;

String _bicimle(String tam, String? kesir) {
  final b = NumberFormat.decimalPattern(L.intlYerel);
  final t = tam.isEmpty ? (kesir == null ? '' : b.format(0)) : b.format(int.parse(tam));
  return kesir == null ? t : '$t${b.symbols.DECIMAL_SEP}$kesir';
}

/// Tutar yazılırken binlikleri ayırır. Nokta ya da virgül önce kuruş ayracı sayılır; ardından üçüncü
/// hane gelirse binlik olduğu anlaşılır. Böylece "1.500.000" ve "1,500,000" her dilde aynı sonucu,
/// "1250.50" da 1.250,50'yi verir ve kullanıcı ne kaydedileceğini yazarken görür.
class TutarBicimi extends TextInputFormatter {
  const TutarBicimi();

  static const _enCokHane = 13;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue eski, TextEditingValue yeni) {
    if (yeni.text == eski.text) return yeni;
    if (yeni.text.trim().isEmpty) return yeni;
    final e = eski.text, y = yeni.text;
    var bas = 0;
    while (bas < e.length && bas < y.length && e[bas] == y[bas]) {
      bas++;
    }
    var son = 0;
    while (son < e.length - bas && son < y.length - bas && e[e.length - 1 - son] == y[y.length - 1 - son]) {
      son++;
    }
    var eklenen = latinRakam(y.substring(bas, y.length - son)).trim();
    final silinen = e.substring(bas, e.length - son);
    final imlec = yeni.selection.isValid ? yeni.selection.extentOffset : y.length;

    // Yapıştırma ya da toplu giriş: ayraç içeriyorsa metnin tamamı bir tutar olarak okunur.
    if (eklenen.length > 1 && !RegExp(r'^\d+$').hasMatch(eklenen) || (e.isEmpty && eklenen.length > 1)) {
      final v = tutarOku(y);
      if (v == null || v >= 1e13) return eski;
      return _sonda(tutarYaz(v));
    }

    var onceki = y.substring(0, bas);
    final sonraki = y.substring(y.length - son);
    // Geri tuşu yalnızca binlik ayracını sildiyse kullanıcının silmek istediği önündeki rakamdır.
    if (eklenen.isEmpty &&
        silinen.length == 1 &&
        silinen != _ondalikAyrac &&
        !_rakam(silinen) &&
        eski.selection.isCollapsed &&
        eski.selection.baseOffset == bas + 1 &&
        onceki.isNotEmpty) {
      onceki = onceki.substring(0, onceki.length - 1);
    }

    final (solTam, solKesir) = _ayir(onceki);
    final (sagTam, sagKesir) = _ayir(sonraki);
    if (eklenen == '.' || eklenen == ',') {
      // Yeni ayraç: daha önceki kuruş ayracı kalkmaz; Hint yazımı "15,00,000" bunun dışındadır.
      final hint = L.intlYerel == 'hi' && solKesir?.length == 2 && sagTam.isEmpty;
      if ((solKesir != null && !hint) || sagKesir != null || sagTam.length > 2) return eski;
      return _kur(solTam + (solKesir ?? ''), sagTam, sagTam.length);
    }
    if (!RegExp(r'^\d*$').hasMatch(eklenen)) return eski;

    String tam;
    String? kesir;
    if (solKesir != null) {
      tam = solTam;
      kesir = solKesir + eklenen + sagTam;
    } else {
      tam = solTam + eklenen + sagTam;
      kesir = sagKesir;
    }
    if (kesir != null && kesir.length > 2) {
      tam += kesir;
      kesir = null;
    }
    final sagdaki = sagTam.length + (sagKesir == null ? 0 : sagKesir.length + 1);
    // Bütün metin seçiliyken yazıldıysa ya da imleç sondaysa sağda bir şey kalmaz.
    return _kur(tam, kesir, imlec >= y.length ? 0 : sagdaki, eski: eski);
  }

  static bool _rakam(String s) => RegExp(r'^\d+$').hasMatch(latinRakam(s));

  /// Alandaki (bizim biçimlediğimiz) metin parçasını tam ve kuruş hanelerine ayırır.
  static (String, String?) _ayir(String s) {
    final i = s.indexOf(_ondalikAyrac);
    String haneler(String t) => latinRakam(t).replaceAll(RegExp(r'\D'), '');
    return i < 0 ? (haneler(s), null) : (haneler(s.substring(0, i)), haneler(s.substring(i + 1)));
  }

  /// [sagda]: imlecin sağında kalan rakam ve kuruş ayracı sayısı.
  static TextEditingValue _kur(String tam, String? kesir, int sagda, {TextEditingValue? eski}) {
    if (tam.length > _enCokHane) {
      tam = tam.replaceFirst(RegExp('^0+'), '');
      if (tam.length > _enCokHane) return eski ?? _sonda(_bicimle(tam.substring(0, _enCokHane), null));
    }
    final t = _bicimle(tam, kesir);
    var i = t.length;
    for (var k = 0; k < sagda && i > 0;) {
      i--;
      if (_rakam(t[i]) || t[i] == _ondalikAyrac) k++;
    }
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: i));
  }

  static TextEditingValue _sonda(String t) =>
      TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
}
