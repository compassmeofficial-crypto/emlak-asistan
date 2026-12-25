import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/tutar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const _bicim = TutarBicimi();

TextEditingValue _deger(String t, [int? i]) =>
    TextEditingValue(text: t, selection: TextSelection.collapsed(offset: i ?? t.length));

/// Klavyeden tek tek yazar.
TextEditingValue yaz(String s, [TextEditingValue? v]) {
  var d = v ?? _deger('');
  for (final c in s.split('')) {
    final i = d.selection.extentOffset;
    d = _bicim.formatEditUpdate(d, _deger(d.text.replaceRange(i, i, c), i + 1));
  }
  return d;
}

TextEditingValue geri(TextEditingValue d) {
  final i = d.selection.extentOffset;
  if (i == 0) return d;
  return _bicim.formatEditUpdate(d, _deger(d.text.replaceRange(i - 1, i, ''), i - 1));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await L.baslat();
  });
  tearDown(() => L.sec('tr'));

  test('tutarOku her yazım biçimini doğru okur', () {
    const beklenen = <String, double?>{
      '25,000': 25000, '25.000': 25000, '25 000': 25000, '25\u00a0000': 25000, '25\u202f000': 25000,
      '1,500,000': 1500000, '1.500.000': 1500000, '1500000': 1500000, '15,00,000': 1500000,
      '1250.50': 1250.5, '1250,50': 1250.5, '1,250.50': 1250.5, '1.250,50': 1250.5, '1250.5': 1250.5,
      '85,5': 85.5, '85.5': 85.5, '0,500': 0.5, '₺1.500.000': 1500000, '1.500.000 TL': 1500000,
      '۲۵٬۰۰۰': 25000, '٢٥٬٠٠٠': 25000, '۱۲۵۰٫۵۰': 1250.5,
      '': null, 'abc': null, '1.50.00': null, '1,5,5': null, '-5': null, '1.500,000.00': null,
    };
    beklenen.forEach((g, b) => expect(tutarOku(g), b, reason: '"$g"'));
  });

  test('20 dilde tek tek yazılan tutar doğru okunur ve gösterilen değer geri okunabilir', () async {
    const girdiler = <String, double>{
      '1500000': 1500000, '1.500.000': 1500000, '1,500,000': 1500000, '25,000': 25000, '25.000': 25000,
      '1250.50': 1250.5, '1250,50': 1250.5, '1.250,50': 1250.5, '1,250.50': 1250.5, '7': 7, '900,000': 900000,
    };
    expect(kDiller, hasLength(20));
    for (final d in kDiller) {
      await L.sec(d.kod);
      girdiler.forEach((g, b) {
        final t = yaz(g).text;
        expect(tutarOku(t), b, reason: '${d.kod}: "$g" yazıldı, "$t" göründü');
      });
      // Yapıştırma.
      for (final g in ['1.500.000', '1,500,000', '1500000', '₺1.500.000', '1.500.000 TL']) {
        expect(tutarOku(_bicim.formatEditUpdate(_deger(''), _deger(g)).text), 1500000, reason: '${d.kod}: $g');
      }
      for (final v in [0, 5, 999, 1000, 25000, 1500000, 1250.5, 1250.05, 999999999]) {
        expect(tutarOku(tutarYaz(v)), v, reason: '${d.kod}: $v -> ${tutarYaz(v)}');
      }
    }
  });

  test('20 dilde metrekare küsuru korunur, Arapça ve Farsça rakamlar okunur', () async {
    for (final d in kDiller) {
      await L.sec(d.kod);
      for (final (g, b) in const [('85,5', 85.5), ('85.5', 85.5), ('85', 85.0), ('۱۲۵۰۰۰۰', 1250000.0), ('١٢٥٠٠٠٠', 1250000.0)]) {
        expect(tutarOku(yaz(g).text), b, reason: '${d.kod}: $g');
      }
      for (final g in ['1.250.000 TL', '۱٬۲۵۰٬۰۰۰', '١٬٢٥٠٬٠٠٠']) {
        expect(tutarOku(_bicim.formatEditUpdate(_deger(''), _deger(g)).text), 1250000, reason: '${d.kod}: $g');
      }
    }
  });

  test('Hint yazımı 15,00,000 kabul edilir', () async {
    await L.sec('hi');
    expect(yaz('15,00,000').text, '15,00,000');
  });

  test('yazarken binlikler dile göre görünür', () async {
    expect(yaz('1500000').text, '1.500.000');
    expect(yaz('1250.50').text, '1.250,50');
    await L.sec('en');
    expect(yaz('1500000').text, '1,500,000');
    expect(yaz('25,000').text, '25,000');
    expect(yaz('1250.50').text, '1,250.50');
  });

  test('silme: ayraç engel olmaz, hane kaymaz', () {
    var d = yaz('1500000');
    final gorulen = <String>[];
    while (d.text.isNotEmpty) {
      d = geri(d);
      gorulen.add(d.text);
    }
    expect(gorulen, ['150.000', '15.000', '1.500', '150', '15', '1', '']);
    // İmleç binlik ayracının hemen sağındayken geri tuşu önündeki rakamı siler.
    final o = geri(_deger('1.500', 2));
    expect(o.text, '500');
    // Kuruş silinir.
    d = yaz('1250,50');
    d = geri(geri(d));
    expect(tutarOku(yaz('7', d).text), 1250.7);
    d = geri(geri(yaz('1250,50')));
    expect(geri(d).text, '1.250');
  });

  test('ortaya rakam eklenince imleç yerinde kalır', () {
    final d = yaz('9', _deger('1.500.000', 3)); // 1.5|00.000
    expect(d.text, '15.900.000');
    expect(d.text.substring(d.selection.extentOffset), '00.000');
  });

  test('ortadaki rakamlar silinip yenisi yazılabilir; yanlış karakter alınmaz', () {
    expect(yaz('12a-3').text, '123');
    expect(yaz('12,,5').text, '12,5');
    expect(yaz('12345678901234567').text, '1.234.567.890.123');
    // Tamamı seçiliyken yazmak.
    final secili = const TextEditingValue(
        text: '1.500', selection: TextSelection(baseOffset: 0, extentOffset: 5));
    expect(_bicim.formatEditUpdate(secili, _deger('9')).text, '9');
    expect(_bicim.formatEditUpdate(secili, _deger('2500')).text, '2.500');
    // Biçimli tutarın sonuna sıfır yapıştırmak.
    expect(_bicim.formatEditUpdate(_deger('1.500'), _deger('1.500000')).text, '1.500.000');
  });
}
