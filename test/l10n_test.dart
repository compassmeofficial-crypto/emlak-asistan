import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

Map<String, String> _oku(String kod) {
  final m = json.decode(File('assets/l10n/$kod.json').readAsStringSync()) as Map<String, dynamic>;
  return {for (final e in m.entries) e.key: e.value as String};
}

Set<String> _yerTutucular(String s) =>
    RegExp(r'\{[A-Za-z0-9_]+\}').allMatches(s).map((e) => e.group(0)!).toSet();

void main() {
  final tr = _oku('tr');

  test('20 dil tanımlı', () {
    expect(kDiller.length, 20);
    expect(kDiller.map((d) => d.kod).toSet().length, 20);
  });

  for (final d in kDiller) {
    group('çeviri dosyası ${d.kod}', () {
      late Map<String, String> m;
      setUpAll(() => m = _oku(d.kod));

      test('anahtarlar Türkçe ile aynı', () {
        expect(m.keys.toSet(), tr.keys.toSet());
      });

      test('boş metin yok', () {
        for (final e in m.entries) {
          expect(e.value.trim().isNotEmpty, true, reason: e.key);
        }
      });

      test('yer tutucular Türkçe ile aynı', () {
        for (final e in tr.entries) {
          expect(_yerTutucular(m[e.key]!), _yerTutucular(e.value), reason: e.key);
        }
      });

      test('satır sonu sayısı Türkçe ile aynı', () {
        for (final e in tr.entries) {
          expect('\n'.allMatches(m[e.key]!).length, '\n'.allMatches(e.value).length,
              reason: e.key);
        }
      });
    });
  }

  test('L.t: yer tutucu doldurur, eksik anahtarda Türkçe/anahtara düşer', () {
    L.sinamaYukle('en', {'a': 'Merhaba {ad}', 'b': 'Yalnız Türkçe'}, {'a': 'Hello {ad}'});
    expect(L.t('a', {'ad': 'Ali'}), 'Hello Ali');
    expect(L.t('b'), 'Yalnız Türkçe');
    expect(L.t('yok.anahtar'), 'yok.anahtar');
    L.sinamaDosyadan();
  });

  test('cihaz dili eşleme', () {
    expect(L.cihazDili(const ui.Locale('de', 'DE')), 'de');
    expect(L.cihazDili(const ui.Locale('zh', 'CN')), 'zh');
    expect(L.cihazDili(const ui.Locale('in')), 'id');
    expect(L.cihazDili(const ui.Locale('az')), 'az');
    expect(L.cihazDili(const ui.Locale('sv')), 'en');
  });

  test('sağdan sola diller', () {
    expect(L.bilgi('ar').sagdanSola, true);
    expect(L.bilgi('fa').sagdanSola, true);
    expect(L.bilgi('tr').sagdanSola, false);
  });

  test('PDF dilleri uygulama dillerinin alt kümesi ve Latin/Kiril/Yunan', () {
    for (final k in L.pdfDilKodlari) {
      expect(L.destekliMi(k), true, reason: k);
    }
    for (final k in ['ar', 'fa', 'zh', 'ja', 'ko', 'hi']) {
      expect(L.pdfDilKodlari.contains(k), false, reason: k);
    }
  });

  test('intl tarih ve sayı biçimleri her dilde çalışır', () async {
    for (final d in kDiller) {
      await initializeDateFormatting(d.kod);
      final s = DateFormat.yMMMd(d.kod).format(DateTime(2026, 12, 20));
      expect(s.isNotEmpty, true, reason: d.kod);
      final n = NumberFormat.decimalPatternDigits(locale: d.kod, decimalDigits: 1).format(1234.5);
      expect(n.isNotEmpty, true, reason: d.kod);
    }
  });
}
