import '../ulke.dart';
import '../l10n.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import '../yatirim.dart';
import 'pdf_imza.dart';

/// Müşteriye gönderilen yatırım sunumu (A4, 4 sayfa).
class YatirimPdf {
  static NumberFormat get _tl =>
      NumberFormat.currency(locale: L.intlYerel, symbol: Para.simge, decimalDigits: 0);

  static const _lacivert = PdfColor.fromInt(0xFF0B1F3A);
  static const _lacivertAcik = PdfColor.fromInt(0xFFE8EEF7);
  static const _kirmizi = PdfColor.fromInt(0xFFC8102E);
  static const _soluk = PdfColor.fromInt(0xFF5B6B82);
  static const _cizgi = PdfColor.fromInt(0xFFE2E8F0);
  static const _acikYazi = PdfColor.fromInt(0xFFB9C6DD);

  static String tl(double v) => _tl.format(v);
  static String yuzde(double v, {int hane = 1}) =>
      L.p('ortak.yuzde', {'n': L.sayi(v, hane)});

  static late pw.Font _sans, _sansBold, _serif, _serifBold;

  static Future<void> _yukle() async {
    pw.Font f(ByteData d) => pw.Font.ttf(d);
    _sans = f(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    _sansBold = f(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    _serif = f(await rootBundle.load('assets/fonts/DejaVuSerif.ttf'));
    _serifBold = f(await rootBundle.load('assets/fonts/DejaVuSerif-Bold.ttf'));
  }

  static pw.TextStyle _s(double size,
          {PdfColor color = _lacivert, bool bold = false, bool serif = false}) =>
      pw.TextStyle(
        font: serif ? (bold ? _serifBold : _serif) : (bold ? _sansBold : _sans),
        fontSize: size,
        color: color,
      );

  static pw.Widget _baslik(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
        child: pw.Row(children: [
          pw.Container(width: 3, height: 15, color: _kirmizi),
          pw.SizedBox(width: 8),
          pw.Text(t, style: _s(14, bold: true, serif: true)),
        ]),
      );

  static pw.Widget _kutu(String etiket, String deger) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.only(right: 8),
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: _lacivertAcik,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(etiket, style: _s(8.5, color: _soluk)),
              pw.SizedBox(height: 4),
              pw.Text(deger, style: _s(15, bold: true, serif: true)),
            ],
          ),
        ),
      );

  static pw.Widget _ust(String ofis, String sayfa) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _cizgi))),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(ofis.isEmpty ? L.p('yatirim_pdf.gayrimenkul_danismanligi') : ofis.toUpperCase(),
                style: _s(8, color: _soluk, bold: true)),
            pw.Text(sayfa, style: _s(8, color: _soluk)),
          ],
        ),
      );

  static pw.Widget _alt(String danisman, String telefon, [String yetkiNo = '']) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(yetkiNo.isEmpty ? danisman : '$danisman · ${L.p('belge.yetki_no_n', {'no': yetkiNo})}',
                style: _s(8, color: _soluk)),
            pw.Text(telefon, style: _s(8, color: _soluk)),
          ],
        ),
      );

  /// Her senaryo için tek çubuk: son değer (lacivert) + toplam net kira (kırmızı).
  static pw.Widget _grafik(List<Senaryo> sn, List<YatirimSonuc> sonuc) {
    double toplam(YatirimSonuc r) =>
        r.sonDeger + (r.toplamNetKira > 0 ? r.toplamNetKira : 0);
    final enBuyuk = sonuc.where((r) => r.ok).fold<double>(0, (m, r) => toplam(r) > m ? toplam(r) : m);
    if (enBuyuk <= 0) return pw.SizedBox();
    int pay(double v) => (v / enBuyuk * 1000).round().clamp(0, 1000);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < sn.length; i++)
          if (sonuc[i].ok)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Row(children: [
                pw.SizedBox(
                    width: 62, child: pw.Text(sn[i].ad, style: _s(8.5, color: _soluk))),
                pw.Expanded(
                  child: pw.Row(children: [
                    if (pay(sonuc[i].sonDeger) > 0)
                      pw.Expanded(
                          flex: pay(sonuc[i].sonDeger),
                          child: pw.Container(height: 16, color: _lacivert)),
                    if (pay(sonuc[i].toplamNetKira) > 0)
                      pw.Expanded(
                          flex: pay(sonuc[i].toplamNetKira),
                          child: pw.Container(height: 16, color: _kirmizi)),
                    pw.Expanded(
                        flex: (1000 - pay(sonuc[i].sonDeger) - pay(sonuc[i].toplamNetKira))
                            .clamp(1, 1000),
                        child: pw.SizedBox()),
                  ]),
                ),
                pw.SizedBox(width: 6),
                pw.SizedBox(
                    width: 74,
                    child: pw.Text(tl(toplam(sonuc[i])),
                        textAlign: pw.TextAlign.right, style: _s(8.5, bold: true))),
              ]),
            ),
        pw.Row(children: [
          pw.Container(width: 8, height: 8, color: _lacivert),
          pw.SizedBox(width: 4),
          pw.Text(L.p('yatirim_pdf.mulkun_son_degeri'), style: _s(8, color: _soluk)),
          pw.SizedBox(width: 12),
          pw.Container(width: 8, height: 8, color: _kirmizi),
          pw.SizedBox(width: 4),
          pw.Text(L.p('yatirim_pdf.toplam_net_kira'), style: _s(8, color: _soluk)),
        ]),
      ],
    );
  }

  static String _senaryoAciklama(Senaryo s) =>
      L.p('yatirim_pdf.senaryo_aciklama', {'d': yuzde(s.degerArtisYuzde), 'k': yuzde(s.kiraArtisYuzde)});

  static Future<Uint8List> bytes({
    required Mulk mulk,
    required YatirimGirdi girdi,
    required List<Senaryo> senaryolar,
    required FiyatKonumu konum,
    required String danisman,
    required String ofis,
    required String telefon,
    required DateTime tarih,
    bool imza = true,
    String yetkiNo = '',
  }) async {
    await _yukle();
    final doc = pw.Document(
      title: L.p('yatirim_pdf.yatirim_sunumu'),
      author: danisman.isEmpty ? ofis : danisman,
    );
    final kira = Yatirim.kiraGetirisi(girdi);
    final sonuclar = [for (final s in senaryolar) Yatirim.hesapla(girdi, s)];
    final turAd =
        mulkTurleri[mulk.tur] ?? mulk.tur;
    final islemAd = mulk.islem == 'kiralik' ? L.p('yatirim_pdf.kiralik') : L.p('yatirim_pdf.satilik');
    final tarihMetin = DateFormat('d MMMM y', L.intlYerel).format(tarih);
    final imzaBlok = await PdfImza.blok(
      ucretsiz: imza,
      danisman: danisman,
      ofis: ofis,
      telefon: telefon,
      normal: _s(8, color: _soluk),
      kalin: _s(8, color: _soluk, bold: true),
    );

    // 1. Kapak
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Container(
        width: double.infinity,
        height: double.infinity,
        color: _lacivert,
        padding: const pw.EdgeInsets.fromLTRB(48, 56, 48, 48),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(ofis.isEmpty ? L.p('yatirim_pdf.gayrimenkul_danismanligi') : ofis.toUpperCase(),
                style: _s(10, color: _acikYazi, bold: true)),
            pw.Spacer(),
            pw.Container(width: 48, height: 4, color: _kirmizi),
            pw.SizedBox(height: 18),
            pw.Text(L.p('yatirim_pdf.yatirim_sunumu_2'), style: _s(11, color: _acikYazi, bold: true)),
            pw.SizedBox(height: 10),
            pw.Text(mulk.baslik.isEmpty ? L.p('yatirim_pdf.tur_islem', {'islem': islemAd, 'tur': turAd}) : mulk.baslik,
                style: _s(30, color: PdfColors.white, bold: true, serif: true)),
            pw.SizedBox(height: 10),
            pw.Text(
                L.p('yatirim_pdf.tur_islem', {'islem': islemAd, 'tur': turAd}) + (mulk.konum.isEmpty ? '' : ' · ${mulk.konum}'),
                style: _s(13, color: _acikYazi)),
            pw.SizedBox(height: 28),
            pw.Text(tl(girdi.alisFiyati),
                style: _s(34, color: PdfColors.white, bold: true, serif: true)),
            pw.Spacer(),
            pw.Container(height: 1, color: _acikYazi),
            pw.SizedBox(height: 12),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(danisman, style: _s(11, color: PdfColors.white, bold: true)),
                pw.Text(telefon, style: _s(11, color: PdfColors.white)),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Text(tarihMetin, style: _s(9, color: _acikYazi)),
          ],
        ),
      ),
    ));

    // 2. Mülk özeti ve fiyat konumu
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _ust(ofis, L.p('yatirim_pdf.mulk_ozeti')),
          _baslik(L.p('yatirim_pdf.mulk_ozeti')),
          pw.Row(children: [
            _kutu(L.p('yatirim_pdf.brut_alan'), '${mulk.m2.toStringAsFixed(0)} m²'),
            if (mulk.yapili && mulk.oda > 0) _kutu(L.p('yatirim_pdf.oda'), '${mulk.oda}'),
            if (mulk.yapili)
              _kutu(L.p('yatirim_pdf.kat'),
                  mulk.toplamKat == null ? '${mulk.kat}' : '${mulk.kat}/${mulk.toplamKat}'),
            if (mulk.yapili) _kutu(L.p('yatirim_pdf.bina_yasi'), '${mulk.binaYasi}'),
          ]),
          pw.SizedBox(height: 8),
          pw.Row(children: [
            if (mulk.m2 > 0)
              _kutu(L.p('yatirim_pdf.birim_fiyat'), '${tl(girdi.alisFiyati / mulk.m2)}/m²'),
            if (mulk.yapili) _kutu(L.p('yatirim_pdf.asansor'), mulk.asansor ? L.p('yatirim_pdf.var') : L.p('yatirim_pdf.yok')),
            if (mulk.yapili) _kutu(L.p('yatirim_pdf.otopark'), mulk.otopark ? L.p('yatirim_pdf.var') : L.p('yatirim_pdf.yok')),
          ]),
          _baslik(L.p('yatirim_pdf.fiyatin_piyasadaki_konumu')),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _cizgi),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(konum.metin, style: _s(11, bold: true)),
                if (konum.yeterli) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                      L.p('yatirim_pdf.bu_mulk', {'birim': tl(konum.mulkBirim), 'medyan': tl(konum.medyanBirim!), 'n': konum.emsalSayisi}),
                      style: _s(9.5, color: _soluk)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                      L.p('yatirim_pdf.emsaller_danismanin_son_12_ayda'),
                      style: _s(8.5, color: _soluk)),
                ],
              ],
            ),
          ),
          if (mulk.notlar.trim().isNotEmpty) ...[
            _baslik(L.p('yatirim_pdf.danisman_notu')),
            pw.Text(mulk.notlar.trim(), style: _s(10.5)),
          ],
          pw.Spacer(),
          _alt(danisman, telefon, yetkiNo),
        ],
      ),
    ));

    // 3. Getiri ve senaryolar
    final orta = sonuclar.length > 1 ? 1 : 0;
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _ust(ofis, L.p('yatirim_pdf.getiri_ve_senaryolar')),
          _baslik(L.p('yatirim_pdf.kira_getirisi_1_yil')),
          pw.Row(children: [
            _kutu(L.p('yatirim_pdf.brut_getiri'), yuzde(kira.brutYuzde, hane: 2)),
            _kutu(L.p('yatirim_pdf.net_getiri'), yuzde(kira.netYuzde, hane: 2)),
            _kutu(L.p('yatirim_pdf.geri_donus'),
                kira.geriDonusYili == null ? '-' : L.p('calculators.n_yil', {'n': L.sayi(kira.geriDonusYili!, 1)})),
          ]),
          _baslik(L.p('yatirim_pdf.yillik_senaryolar', {'n': girdi.yil})),
          pw.TableHelper.fromTextArray(
            headers: ['', L.p('yatirim_pdf.varsayim'), L.p('yatirim_pdf.son_deger'), L.p('yatirim_pdf.net_kira'), L.p('yatirim_pdf.toplam_kazanc'), L.p('yatirim_pdf.yillik')],
            data: [
              for (var i = 0; i < senaryolar.length; i++)
                [
                  senaryolar[i].ad,
                  _senaryoAciklama(senaryolar[i]),
                  tl(sonuclar[i].sonDeger),
                  tl(sonuclar[i].toplamNetKira),
                  '${tl(sonuclar[i].toplamKazanc)}\n(${yuzde(sonuclar[i].toplamGetiriYuzde)})',
                  sonuclar[i].yillikBilesikYuzde == null
                      ? '-'
                      : yuzde(sonuclar[i].yillikBilesikYuzde!),
                ],
            ],
            headerStyle: _s(8.5, color: PdfColors.white, bold: true),
            headerDecoration: const pw.BoxDecoration(color: _lacivert),
            cellStyle: _s(8.5),
            cellAlignments: {
              for (var c = 2; c < 6; c++) c: pw.Alignment.centerRight,
            },
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
            border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: _cizgi),
                bottom: pw.BorderSide(color: _cizgi)),
            oddRowDecoration: const pw.BoxDecoration(color: _lacivertAcik),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
              L.p('yatirim_pdf.yillik_son_deger_ve_net'),
              style: _s(8, color: _soluk)),
          _baslik(L.p('yatirim_pdf.senaryolara_gore_toplam_deger')),
          _grafik(senaryolar, sonuclar),
          if (sonuclar[orta].ok) ...[
            _baslik(L.p('yatirim_pdf.yil_yil', {'ad': senaryolar[orta].ad})),
            pw.TableHelper.fromTextArray(
              headers: [L.p('yatirim_pdf.yil'), L.p('yatirim_pdf.tahmini_deger'), L.p('yatirim_pdf.net_kira')],
              data: [
                for (final y in sonuclar[orta].yillar)
                  ['${y.yil}', tl(y.deger), tl(y.netKira)],
              ],
              headerStyle: _s(8.5, color: PdfColors.white, bold: true),
              headerDecoration: const pw.BoxDecoration(color: _lacivert),
              cellStyle: _s(8.5),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
              },
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _cizgi)),
            ),
          ],
          pw.Spacer(),
          _alt(danisman, telefon, yetkiNo),
        ],
      ),
    ));

    // 4. Varsayımlar, riskler, uyarı
    pw.Widget madde(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('•  ', style: _s(10, color: _kirmizi, bold: true)),
            pw.Expanded(child: pw.Text(t, style: _s(10))),
          ]),
        );

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _ust(ofis, L.p('yatirim_pdf.varsayimlar_ve_riskler')),
          _baslik(L.p('yatirim_pdf.hesapta_kullanilan_varsayimlar')),
          madde(L.p('yatirim_pdf.alis_fiyati', {'tutar': tl(girdi.alisFiyati)})),
          if (girdi.alisMasrafiYuzde > 0)
            madde(L.p('yatirim_pdf.alim_masraflari', {'yuzde': yuzde(girdi.alisMasrafiYuzde), 'tutar': tl(girdi.alisFiyati * (1 + girdi.alisMasrafiYuzde / 100))})),
          madde(L.p('yatirim_pdf.aylik_kira_gider', {'kira': tl(girdi.aylikKira), 'gider': tl(girdi.aylikGider)})),
          madde(L.p('yatirim_pdf.sure', {'n': girdi.yil})),
          madde(L.p('yatirim_pdf.vergiler_finansman_maliyeti_bos_ka')),
          _baslik(L.p('yatirim_pdf.dikkat_edilmesi_gereken_riskler')),
          madde(L.p('yatirim_pdf.piyasa_riski_konut_ve_arsa')),
          madde(L.p('yatirim_pdf.likidite_riski_mulku_istenen_zaman')),
          madde(L.p('yatirim_pdf.kira_riski_kiraci_bulunamayabilir_')),
          madde(L.p('yatirim_pdf.maliyet_riski_aidat_bakim_vergi')),
          _baslik(L.p('yatirim_pdf.onemli_bilgilendirme')),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: _lacivertAcik,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Text(Yatirim.yasalUyari, style: _s(9, color: _lacivert)),
          ),
          pw.Spacer(),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
                color: _lacivert, borderRadius: pw.BorderRadius.circular(10)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(L.p('yatirim_pdf.sorulariniz_icin'), style: _s(9, color: _acikYazi)),
                pw.SizedBox(height: 4),
                pw.Text(danisman.isEmpty ? (ofis.isEmpty ? L.p('yatirim_pdf.danismaniniz') : ofis) : danisman,
                    style: _s(15, color: PdfColors.white, bold: true, serif: true)),
                if (telefon.isNotEmpty)
                  pw.Text(telefon, style: _s(11, color: PdfColors.white)),
              ],
            ),
          ),
          imzaBlok,
        ],
      ),
    ));

    return doc.save();
  }

  static Future<File> dosya(Uint8List b, int? mulkId) async {
    final dir = await getTemporaryDirectory();
    final f = File(
        '${dir.path}/yatirim_${mulkId ?? 0}_${DateTime.now().millisecondsSinceEpoch}.pdf');
    await f.writeAsBytes(b);
    return f;
  }
}
