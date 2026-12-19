import 'dart:io';

import 'package:emlak_asistan/birimfiyat.dart';
import 'package:emlak_asistan/kfe_yukle.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/services/pdf_service.dart';
import 'package:emlak_asistan/valuation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('değerleme PDF\'i (daire + arsa) üretilir ve önizlemeye yazılır', () async {
    await initializeDateFormatting('tr_TR');
    final bf = await birimFiyatYukle();
    final dir = Directory('build/onizleme')..createSync(recursive: true);

    final daire = Mulk(
        baslik: 'Çankaya 3+1', tur: 'daire', il: 'Ankara', ilce: 'Çankaya',
        m2: 135, oda: 3, kat: 4, toplamKat: 8, binaYasi: 6, asansor: true,
        otopark: true, fiyat: 7100000);
    final arsa = Mulk(
        baslik: 'Bodrum ada/parsel kayıtlı arsa', tur: 'arsa', il: 'Muğla',
        ilce: 'Bodrum', m2: 800, ada: '1234', parsel: '5', fiyat: 11640000);

    for (final (ad, m, r) in [
      ('degerleme_daire', daire,
          const ValuationResult(ok: true, low: 6050000, mid: 6340000, high: 6630000,
              confidence: 72, usedCount: 5, explanation: ['5 emsal kullanıldı.'])),
      ('degerleme_arsa', arsa,
          const ValuationResult(ok: true, low: 11160000, mid: 11640000, high: 12230000,
              confidence: 72, usedCount: 5, explanation: ['5 emsal kullanıldı.'])),
    ]) {
      final d = devletTahmini(bf, il: m.il, tur: m.tur, islem: 'satilik', m2: m.m2);
      final resmi = <String>[
        if (d.tamam) '${d.kaynak}: ${d.ilAdi}, ${d.donem}: ${PdfService.tl(d.birim!)}/m²',
        if (d.tamam && d.toplam != null)
          'Yaklaşık ${PdfService.tl(d.toplamDusuk!)} - ${PdfService.tl(d.toplamYuksek!)}',
        if (!d.tamam && d.neden != null) d.neden!,
      ];
      expect(resmi, isNotEmpty);
      final b = await PdfService.propertyPdfBytes(
          mulk: m, danisman: 'Ayşe Kaya', ofis: 'Kaya Emlak', telefon: '0532 111 22 33',
          degerleme: r, resmiVeri: resmi);
      expect(String.fromCharCodes(b.take(5)), '%PDF-');
      expect(b.length, greaterThan(5000));
      File('${dir.path}/$ad.pdf').writeAsBytesSync(b);
    }
  });

  group('PdfService.pdfAdi', () {
    test('her zaman .pdf ile biter, uzantı çiftlenmez', () {
      expect(PdfService.pdfAdi('sunum'), 'sunum.pdf');
      expect(PdfService.pdfAdi('sunum.pdf'), 'sunum.pdf');
      expect(PdfService.pdfAdi('Sunum.PDF'), 'Sunum.pdf');
    });

    test('özel karakterler atılır, Türkçe harfler kalır', () {
      expect(PdfService.pdfAdi('Sunum - Şişli 3+1 / "Daire" & Ofis'), 'Sunum - Şişli 31 Daire Ofis.pdf');
    });

    test('boş ad ve çok uzun ad güvenli kalır', () {
      expect(PdfService.pdfAdi('  '), 'sunum.pdf');
      expect(PdfService.pdfAdi('///'), 'sunum.pdf');
      expect(PdfService.pdfAdi('a' * 200).length, lessThanOrEqualTo(64));
    });
  });
}
