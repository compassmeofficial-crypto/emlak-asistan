import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/services/pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Arapça, Farsça ve Çince yalnızca müşteri sunumunda seçilir', () {
    for (final k in ['ar', 'fa', 'zh']) {
      expect(L.sunumDilKodlari.contains(k), true, reason: k);
      expect(L.pdfDilKodlari.contains(k), false, reason: k);
    }
  });

  test('müşteri sunumu bütün sunum dillerinde üretilir', () async {
    await initializeDateFormatting();
    for (final k in L.sunumDilKodlari) {
      await L.pdfSec(k);
      expect(L.pdfKod, k);
      final b = await L.pdfIcinCalistir(() => PdfService.propertyPdfBytes(
            mulk: Mulk(
                baslik: 'Kadıköy 3+1', tur: 'daire', il: 'İstanbul', ilce: 'Kadıköy',
                m2: 135, oda: 3, kat: 4, toplamKat: 8, binaYasi: 6, fiyat: 7100000,
                notlar: 'Güneş alan daire.'),
            danisman: 'Ayşe Kaya', ofis: 'Kaya Emlak', telefon: '0532 111 22 33',
          ));
      expect(String.fromCharCodes(b.take(5)), '%PDF-', reason: k);
    }
  });

  test('Çince yazı tipi çevirilerdeki bütün Çince karakterleri içerir', () {
    final metin = (json.decode(File('assets/l10n/zh.json').readAsStringSync()) as Map).values.join();
    final han = metin.runes.where((r) => r >= 0x3000 && r <= 0x9fff || r >= 0xff00 && r <= 0xffef).toSet();
    for (final f in ['Regular', 'Bold']) {
      final font = pw.Font.ttf(File('assets/fonts/NotoSansSC-$f.ttf').readAsBytesSync().buffer.asByteData());
      final pdfFont = font.getFont(pw.Context(document: pw.Document().document));
      expect(han.where((r) => !pdfFont.isRuneSupported(r)).map(String.fromCharCode).toList(), isEmpty, reason: f);
    }
  });
}
