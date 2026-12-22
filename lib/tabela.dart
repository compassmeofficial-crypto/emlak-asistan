import 'dart:typed_data';
import 'kesif.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'app_state.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/dil_menusu.dart' show pdfDiliSor;
import 'services/pdf_service.dart';
import 'widgets.dart';

/// Yazdırılabilir A4 "SATILIK / KİRALIK" tabelası. QR okutulunca emlakçının WhatsApp'ında
/// ilana özel hazır bir mesaj açılır.
class Tabela {
  /// QR'ın açacağı WhatsApp bağlantısı.
  static String whatsappAdresi(String telefon, String mesaj) =>
      'https://wa.me/${waNumber(telefon)}?text=${Uri.encodeComponent(mesaj)}';

  static String _buyuk(String s) =>
      (L.pdfKod == 'tr' || L.pdfKod == 'az' ? s.replaceAll('i', 'İ') : s).toUpperCase();

  static Future<Uint8List> bytes({
    required Mulk mulk,
    required String qr,
    required String danisman,
    required String ofis,
    required String telefon,
    required String yetkiNo,
    required bool imza,
  }) async {
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final kalin = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: normal, bold: kalin));
    final kiralik = mulk.islem == 'kiralik';
    final renk = PdfColor.fromInt(kiralik ? 0xFF1D4ED8 : 0xFFC8102E);
    final lacivert = PdfColor.fromInt(0xFF0B1F3A);
    final olcu = [
      if (mulk.m2 > 0) '${mulk.m2.toStringAsFixed(0)} m²',
      if (mulk.yapili && mulk.oda > 0) L.p('models.n_oda', {'n': mulk.oda}),
    ].join('  ·  ');

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Container(
          height: 230,
          color: renk,
          alignment: pw.Alignment.center,
          child: pw.FittedBox(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 30),
              child: pw.Text(_buyuk(L.p(kiralik ? 'ortak.kiralik' : 'ortak.satilik')),
                  style: pw.TextStyle(fontSize: 120, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(40, 26, 40, 0),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (mulk.baslik.isNotEmpty)
              pw.Text(mulk.baslik,
                  maxLines: 2, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: lacivert)),
            if (mulk.konum.isNotEmpty)
              pw.Text(mulk.konum, style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
            pw.SizedBox(height: 12),
            if (mulk.fiyat > 0)
              pw.Text('${PdfService.tl(mulk.fiyat)}${kiralik ? L.p('ortak.her_ay') : ''}',
                  style: pw.TextStyle(fontSize: 40, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFFB98A2C))),
            if (olcu.isNotEmpty) pw.Text(olcu, style: const pw.TextStyle(fontSize: 18)),
          ]),
        ),
        pw.Spacer(),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(40, 0, 40, 30),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: renk, width: 3), borderRadius: pw.BorderRadius.circular(10)),
              child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 190, height: 190),
            ),
            pw.SizedBox(width: 24),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(L.p('tabela.qr_baslik'),
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: renk)),
                pw.SizedBox(height: 4),
                pw.Text(L.p('tabela.qr_metin'), style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                pw.SizedBox(height: 14),
                pw.Text(telefon, style: pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold, color: lacivert)),
                if (danisman.isNotEmpty || ofis.isNotEmpty)
                  pw.Text([danisman, ofis].where((e) => e.isNotEmpty).join(' · '),
                      style: const pw.TextStyle(fontSize: 14)),
                if (yetkiNo.isNotEmpty)
                  pw.Text(L.p('belge.yetki_no_n', {'no': yetkiNo}),
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              ]),
            ),
          ]),
        ),
        if (imza)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 14),
            child: pw.Center(
                child: pw.Text('Compass Pro', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500))),
          ),
      ]),
    ));
    return doc.save();
  }

  /// Profilde telefon yoksa uyarır; varsa dil sorar, tabelayı üretip paylaşır.
  static Future<void> paylas(BuildContext context, AppState s, Mulk m) async {
    if (s.telefon.trim().isEmpty) {
      snack(context, L.t('tabela.telefon_yok'));
      return;
    }
    // WhatsApp mesajını emlakçının kendi dilinde, PDF'i seçilen dilde hazırla.
    final mesaj = L.t('tabela.wa_mesaj', {'baslik': m.baslik});
    if (await pdfDiliSor(context) == null || !context.mounted) return;
    try {
      await L.pdfIcinCalistir(() async {
        final b = await bytes(
          mulk: m,
          qr: whatsappAdresi(s.telefon, mesaj),
          danisman: s.adSoyad,
          ofis: s.ofis,
          telefon: s.telefon,
          yetkiNo: s.yetkiNo,
          imza: !s.isPro,
        );
        await PdfService.shareBytes(b, '${L.p('tabela.baslik')} ${m.baslik}', text: L.p('tabela.baslik'));
        await kesifIsaretle(s, 'tabela');
      });
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
  }
}
