import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../valuation.dart';

class PdfService {
  static final NumberFormat _tl =
      NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 0);

  static String tl(double v) => _tl.format(v);

  static String _round(double v) => _tl.format((v / 10000).round() * 10000);

  /// Türkçe karakterler için gömülü yazı tipi kullanılır (assets/fonts).
  static Future<pw.ThemeData> _theme() async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    return pw.ThemeData.withFont(base: regular, bold: bold);
  }

  static pw.Widget _row(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 140,
              child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700)),
            ),
            pw.Expanded(child: pw.Text(v)),
          ],
        ),
      );

  /// Mülk sunumu; [degerleme] verilirse fiyat aralığı ve açıklama eklenir.
  static Future<File> propertyPdf({
    required Mulk mulk,
    required String danisman,
    required String ofis,
    required String telefon,
    ValuationResult? degerleme,
    List<String> resmiVeri = const [],
    bool imza = true,
  }) async {
    final bytes = await propertyPdfBytes(
      mulk: mulk,
      danisman: danisman,
      ofis: ofis,
      telefon: telefon,
      degerleme: degerleme,
      resmiVeri: resmiVeri,
      imza: imza,
    );
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/sunum_${mulk.id ?? 0}_${DateTime.now().millisecondsSinceEpoch}.pdf');
    await file.writeAsBytes(bytes);
    return file;
  }

  /// Dosya sistemine dokunmadan PDF baytları üretir (testte ve web'de çalışır).
  static Future<Uint8List> propertyPdfBytes({
    required Mulk mulk,
    required String danisman,
    required String ofis,
    required String telefon,
    ValuationResult? degerleme,
    List<String> resmiVeri = const [],
    bool imza = true,
  }) async {
    final doc = pw.Document(theme: await _theme());
    final turAd = {'daire': 'Daire', 'arsa': 'Arsa', 'isyeri': 'İşyeri'}[mulk.tur] ??
        mulk.tur;
    final islemAd = mulk.islem == 'kiralik' ? 'Kiralık' : 'Satılık';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (ctx) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey500)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(ofis.isEmpty ? 'Gayrimenkul Danışmanı' : ofis,
                        style: pw.TextStyle(
                            fontSize: 16, fontWeight: pw.FontWeight.bold)),
                    if (danisman.isNotEmpty) pw.Text(danisman),
                  ],
                ),
                if (telefon.isNotEmpty) pw.Text(telefon),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(mulk.baslik.isEmpty ? 'Mülk sunumu' : mulk.baslik,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('$islemAd $turAd${mulk.konum.isEmpty ? '' : ' · ${mulk.konum}'}'),
          pw.SizedBox(height: 14),
          if (mulk.fiyat > 0)
            pw.Text(_tl.format(mulk.fiyat),
                style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          if (mulk.m2 > 0) _row('Brüt alan', '${mulk.m2.toStringAsFixed(0)} m²'),
          if (mulk.tur != 'arsa') ...[
            if (mulk.oda > 0) _row('Oda sayısı', '${mulk.oda}'),
            _row('Bulunduğu kat',
                mulk.toplamKat == null ? '${mulk.kat}' : '${mulk.kat} / ${mulk.toplamKat}'),
            _row('Bina yaşı', '${mulk.binaYasi}'),
            _row('Asansör', mulk.asansor ? 'Var' : 'Yok'),
            _row('Otopark', mulk.otopark ? 'Var' : 'Yok'),
          ],
          if (mulk.ada.isNotEmpty || mulk.parsel.isNotEmpty)
            _row('Ada / Parsel', '${mulk.ada} / ${mulk.parsel}'),
          if (mulk.notlar.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text(mulk.notlar),
          ],
          if (degerleme != null && degerleme.ok) ...[
            pw.SizedBox(height: 18),
            pw.Text('Değer aralığı',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Text('${_round(degerleme.low)} - ${_round(degerleme.high)}',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.Text('Orta değer: ${_round(degerleme.mid)}   '
                'Güven puanı: ${degerleme.confidence}/100   '
                'Emsal sayısı: ${degerleme.usedCount}'),
            pw.SizedBox(height: 6),
            for (final line in degerleme.explanation) pw.Bullet(text: line),
          ],
          if (resmiVeri.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text('Resmî veriyle karşılaştırma',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            for (final line in resmiVeri) pw.Bullet(text: line),
          ],
          pw.SizedBox(height: 24),
          pw.Text(
            'Bu belge bilgilendirme amaçlıdır; resmi değerleme raporu yerine geçmez. '
            'Değerler danışmanın girdiği emsallere dayalı istatistiksel tahmindir.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          if (imza)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text('Emlak Asistan ile hazırlandı',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
            ),
        ],
      ),
    );

    return doc.save();
  }

  /// Baytları dosya yolu olmadan paylaşır; web ve mobilde aynı yol.
  static Future<void> shareBytes(Uint8List bytes, String ad, {String? text}) async {
    await Share.shareXFiles(
      [XFile.fromData(bytes, mimeType: 'application/pdf', name: ad)],
      text: text,
    );
  }

  static Future<void> share(File file, {String? text}) async {
    await Share.shareXFiles([XFile(file.path)], text: text);
  }
}
