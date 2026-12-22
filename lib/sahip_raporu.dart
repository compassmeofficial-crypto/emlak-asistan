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

/// Mülk sahibine gönderilen dönem raporu: son 30 günün gösterimleri, müşteri ilgisi,
/// uygun müşteri sayısı ve son değerleme. Metinler PDF dilinde yazılır.
class SahipRaporu {
  static const gun = 30;

  /// Rapor dönemindeki (son [gun] gün, başlamış) gösterimler, yeniden eskiye.
  static List<Randevu> gosterimler(Mulk m, List<Randevu> randevular, DateTime simdi) => [
        for (final r in randevular)
          if (r.mulkId == m.id &&
              r.tur == 'gosterim' &&
              r.baslangic.isBefore(simdi) &&
              simdi.difference(r.baslangic).inDays < gun)
            r
      ]..sort((a, b) => b.baslangic.compareTo(a.baslangic));

  static Future<Uint8List> bytes({
    required Mulk mulk,
    required List<Randevu> gosterimler,
    required int eslesen,
    required DegerlemeKaydi? degerleme,
    required String danisman,
    required String ofis,
    required String telefon,
    required DateTime simdi,
  }) async {
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final kalin = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: normal, bold: kalin));
    final lacivert = PdfColor.fromInt(0xFF0B1F3A);
    final altin = PdfColor.fromInt(0xFFB98A2C);
    final ilgiSayisi = {
      for (final i in const ['sicak', 'ilik', 'soguk']) i: gosterimler.where((r) => r.ilgi == i).length,
    };
    final ilgiRenk = {
      'sicak': PdfColor.fromInt(0xFFEF4444),
      'ilik': PdfColor.fromInt(0xFFF59E0B),
      'soguk': PdfColor.fromInt(0xFF3B82F6),
    };

    pw.Widget kutu(String baslik, String deger, {PdfColor? renk}) => pw.Expanded(
          child: pw.Container(
            margin: const pw.EdgeInsets.only(right: 8),
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
                borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(baslik, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              pw.SizedBox(height: 4),
              pw.Text(deger,
                  style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: renk ?? lacivert)),
            ]),
          ),
        );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (ctx) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(color: lacivert, borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(L.p('rapor.baslik'),
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            pw.SizedBox(height: 4),
            pw.Text('${mulk.baslik} · ${L.p('rapor.donem', {'n': gun})} · ${fmtDate(simdi)}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey300)),
          ]),
        ),
        pw.SizedBox(height: 14),
        pw.Row(children: [
          kutu(L.p('rapor.portfoyde'), L.p('rapor.gun', {'n': simdi.difference(mulk.olusturma).inDays})),
          kutu(L.p('rapor.gosterim'), '${gosterimler.length}'),
          kutu(L.p('rapor.eslesen'), '$eslesen'),
        ]),
        pw.SizedBox(height: 8),
        pw.Row(children: [
          kutu(L.p('rapor.fiyat'), PdfService.tl(mulk.fiyat), renk: altin),
          kutu(
              L.p('rapor.deger'),
              degerleme == null
                  ? '-'
                  : '${PdfService.tl(degerleme.alt)} – ${PdfService.tl(degerleme.ust)}'),
        ]),
        pw.SizedBox(height: 16),
        pw.Text(L.p('rapor.ilgi'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Row(children: [
          for (final e in ilgiSayisi.entries)
            pw.Container(
              margin: const pw.EdgeInsets.only(right: 8),
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: pw.BoxDecoration(
                  color: ilgiRenk[e.key], borderRadius: pw.BorderRadius.circular(10)),
              child: pw.Text('${L.p('ilgi.${e.key}')}: ${e.value}',
                  style: pw.TextStyle(fontSize: 10, color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
            ),
        ]),
        pw.SizedBox(height: 16),
        pw.Text(L.p('rapor.notlar'), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        if (gosterimler.isEmpty)
          pw.Text(L.p('rapor.yok'), style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))
        else
          for (final r in gosterimler)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.SizedBox(width: 90, child: pw.Text(fmtDate(r.baslangic), style: const pw.TextStyle(fontSize: 10))),
                pw.SizedBox(
                    width: 60,
                    child: pw.Text(r.ilgi.isEmpty ? '-' : L.p('ilgi.${r.ilgi}'),
                        style: pw.TextStyle(fontSize: 10, color: ilgiRenk[r.ilgi] ?? PdfColors.grey700))),
                pw.Expanded(child: pw.Text(r.geriNot, style: const pw.TextStyle(fontSize: 10))),
              ]),
            ),
        pw.SizedBox(height: 24),
        pw.Divider(color: PdfColors.grey400),
        pw.Text([danisman, ofis, telefon].where((e) => e.isNotEmpty).join(' · '),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
      ],
    ));
    return doc.save();
  }

  /// Dil sorulur, rapor hazırlanır ve paylaşılır (WhatsApp, e-posta...).
  static Future<void> paylas(BuildContext context, AppState s, Mulk m) async {
    if (await pdfDiliSor(context) == null || !context.mounted) return;
    try {
      final simdi = DateTime.now();
      final d = (await s.degerlemelerOf(m.id!)).firstOrNull;
      await L.pdfIcinCalistir(() async {
        final b = await bytes(
          mulk: m,
          gosterimler: gosterimler(m, s.randevular, simdi),
          eslesen: s.eslesmelerMulk(m).where((r) => r.exact).length,
          degerleme: d,
          danisman: s.adSoyad,
          ofis: s.ofis,
          telefon: s.telefon,
          simdi: simdi,
        );
        await PdfService.shareBytes(b, '${L.p('rapor.baslik')} ${m.baslik}', text: L.p('rapor.baslik'));
        await kesifIsaretle(s, 'sahip_raporu');
      });
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
  }
}
