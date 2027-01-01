import '../l10n.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models.dart';
import '../valuation.dart';
import 'pdf_imza.dart';
import '../cevre_analizi.dart';
import '../deprem.dart';
import '../doviz.dart';
import '../magaza.dart';

class PdfService {
  static NumberFormat get _tl =>
      NumberFormat.currency(locale: L.intlYerel, symbol: '₺', decimalDigits: 0);

  static String tl(double v) => _tl.format(v);

  static String _round(double v) => _tl.format((v / 10000).round() * 10000);

  /// Türkçe karakterler için gömülü yazı tipi kullanılır (assets/fonts).
  /// Arapça ve Farsça harfler DejaVu'da vardır; Çince için Noto Sans SC yüklenir.
  static Future<pw.ThemeData> _theme() async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    if (L.pdfKod == 'zh') {
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf')),
        bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansSC-Bold.ttf')),
        fontFallback: [regular],
      );
    }
    return pw.ThemeData.withFont(base: regular, bold: bold);
  }

  static bool get _sagdanSola => L.bilgi(L.pdfKod).sagdanSola;

  /// Sağdan sola belgede Latin harfli metin (ilan başlığı, telefon, not) kendi yönünde yazılır;
  /// yoksa uzun metnin satır sırası bozulur ve "m²" "m2" olur.
  static pw.Widget _metin(String t, {pw.TextStyle? style}) =>
      _sagdanSola && !RegExp(r'[\u0590-\u08FF]').hasMatch(t)
          ? pw.Text(t, style: style, textDirection: pw.TextDirection.ltr, textAlign: pw.TextAlign.right)
          : pw.Text(t, style: style);

  static pw.Widget _row(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 140,
              child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700)),
            ),
            pw.Expanded(child: _metin(v)),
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
    String yetkiNo = '',
  }) async {
    final bytes = await propertyPdfBytes(
      mulk: mulk,
      danisman: danisman,
      ofis: ofis,
      telefon: telefon,
      degerleme: degerleme,
      resmiVeri: resmiVeri,
      imza: imza,
      yetkiNo: yetkiNo,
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
    String yetkiNo = '',
  }) async {
    final doc = pw.Document(theme: await _theme());
    final turAd = mulkTurleri[mulk.tur] ?? mulk.tur;
    final islemAd = mulk.islem == 'kiralik' ? L.p('pdf_service.kiralik') : L.p('pdf_service.satilik');
    final imzaBlok = await PdfImza.blok(
      ucretsiz: imza,
      danisman: danisman,
      ofis: ofis,
      telefon: telefon,
      normal: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
      kalin: pw.TextStyle(fontSize: 9, color: PdfColors.grey800, fontWeight: pw.FontWeight.bold),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        textDirection: _sagdanSola ? pw.TextDirection.rtl : null,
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
                    _metin(ofis.isEmpty ? L.p('pdf_service.gayrimenkul_danismani') : ofis,
                        style: pw.TextStyle(
                            fontSize: 16, fontWeight: pw.FontWeight.bold)),
                    if (danisman.isNotEmpty) _metin(danisman),
                    if (yetkiNo.isNotEmpty)
                      pw.Text(L.p('belge.yetki_no_n', {'no': yetkiNo}),
                          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                  ],
                ),
                if (telefon.isNotEmpty) _metin(telefon),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          _metin(mulk.baslik.isEmpty ? L.p('pdf_service.mulk_sunumu') : mulk.baslik,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('$islemAd $turAd${mulk.konum.isEmpty ? '' : ' · ${mulk.konum}'}'),
          pw.SizedBox(height: 14),
          if (mulk.fiyat > 0)
            _metin(_tl.format(mulk.fiyat),
                style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          if (mulk.islem != 'kiralik' && Doviz.altinKarsilik(mulk.fiyat) != null)
            pw.Text(Doviz.altinKarsilik(mulk.fiyat)!,
                style: pw.TextStyle(fontSize: 13, color: PdfColor.fromInt(0xFFB98A2C))),
          if (mulk.fiyat > 0 && Doviz.yabanciMod) ...[
            _metin(Doviz.karsilik(mulk.fiyat) ?? '',
                style: const pw.TextStyle(fontSize: 14, color: PdfColors.grey800)),
            if (Doviz.vatandaslikEsiginde(mulk))
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6),
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFFE9B94E), borderRadius: pw.BorderRadius.circular(10)),
                child: pw.Text(L.t('doviz.vatandaslik'),
                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              ),
            pw.SizedBox(height: 4),
            pw.Text(L.t('doviz.kur_notu', {'tarih': Doviz.kurTarihi}),
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
          ],
          if (depremDonemi(mulk) != null)
            pw.Container(
              margin: const pw.EdgeInsets.only(top: 8),
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: pw.BoxDecoration(
                  color: PdfColor.fromInt(depremRenk[depremDonemi(mulk)!]!.toARGB32()),
                  borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Text('${L.t('deprem.baslik')}: ${depremBaslik(depremDonemi(mulk)!)}',
                  style: pw.TextStyle(fontSize: 10, color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
            ),
          if (CevreAnalizi.sonuc(mulk) != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                  '${L.t('cevre.baslik')}: ${[
                    for (final k in CevreAnalizi.kategoriler)
                      '${CevreAnalizi.ad(k)} ${CevreAnalizi.sonuc(mulk)![k]!.sayi}'
                  ].join(' · ')}',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
            ),
          pw.SizedBox(height: 12),
          if (mulk.m2 > 0) _row(L.p('pdf_service.brut_alan'), '${mulk.m2.toStringAsFixed(0)} m²'),
          if (mulk.yapili) ...[
            if (mulk.oda > 0) _row(L.p('pdf_service.oda_sayisi'), '${mulk.oda}'),
            _row(L.p('pdf_service.bulundugu_kat'),
                mulk.toplamKat == null ? '${mulk.kat}' : '${mulk.kat} / ${mulk.toplamKat}'),
            _row(L.p('pdf_service.bina_yasi'), '${mulk.binaYasi}'),
            _row(L.p('pdf_service.asansor'), mulk.asansor ? L.p('pdf_service.var') : L.p('pdf_service.yok')),
            _row(L.p('pdf_service.otopark'), mulk.otopark ? L.p('pdf_service.var') : L.p('pdf_service.yok')),
          ],
          if (mulk.ada.isNotEmpty || mulk.parsel.isNotEmpty)
            _row(L.p('pdf_service.ada_parsel'), '${mulk.ada} / ${mulk.parsel}'),
          if (mulk.notlar.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _metin(mulk.notlar),
          ],
          if (degerleme != null && degerleme.ok) ...[
            pw.SizedBox(height: 18),
            pw.Text(L.p('pdf_service.deger_araligi'),
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Text('${_round(degerleme.low)} - ${_round(degerleme.high)}',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.Text(L.p('pdf.deger_ozet', {'orta': _round(degerleme.mid), 'guven': degerleme.confidence, 'n': degerleme.usedCount})),
            pw.SizedBox(height: 6),
            for (final line in degerleme.explanation) pw.Bullet(text: line),
          ],
          if (resmiVeri.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text(L.p('pdf_service.resmi_veriyle_karsilastirma'),
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            for (final line in resmiVeri) pw.Bullet(text: line),
          ],
          pw.SizedBox(height: 24),
          pw.Text(
            L.p('pdf_service.bu_belge_bilgilendirme_amaclidir_r'),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          imzaBlok,
        ],
      ),
    );

    return doc.save();
  }

  /// Dosya adını güvenli hale getirir: harf, rakam, boşluk ve . _ - kalır; sonu her zaman .pdf olur.
  static String pdfAdi(String ad) {
    var t = ad.trim();
    if (t.toLowerCase().endsWith('.pdf')) t = t.substring(0, t.length - 4);
    t = t.replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) t = 'sunum';
    if (t.length > 60) t = t.substring(0, 60).trim();
    return '$t.pdf';
  }

  /// PDF baytlarını paylaşır. Mobilde önce gerçek bir .pdf dosyası yazılır ve
  /// mime türü verilir; böylece e-posta ve mesajlaşma uygulamalarında ek,
  /// uzantısı ve türüyle gider ve açılır. Web'de baytlar doğrudan paylaşılır.
  static Future<void> shareBytes(Uint8List bytes, String ad, {String? text}) async {
    final dosyaAdi = pdfAdi(ad);
    // Paylaşım penceresi açıkken arkadaki ekranlar uygulama dilinde kalsın.
    if (kIsWeb) {
      await L.pdfDisinda(() => Share.shareXFiles(
            [XFile.fromData(bytes, mimeType: 'application/pdf', name: dosyaAdi)],
            text: text,
          ));
      return;
    }
    final f = await pdfDosyasi(bytes, dosyaAdi);
    await L.pdfDisinda(() => Share.shareXFiles(
          [XFile(f.path, mimeType: 'application/pdf', name: dosyaAdi)],
          text: text,
          sharePositionOrigin: paylasimYeri(),
        ));
  }

  /// Baytları geçici klasörde [ad] adıyla (.pdf) bir dosyaya yazar.
  static Future<File> pdfDosyasi(Uint8List bytes, String ad) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${pdfAdi(ad)}');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  static Future<void> share(File file, {String? text}) async {
    await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')], text: text, sharePositionOrigin: paylasimYeri());
  }
}
