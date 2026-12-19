import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import '../yatirim.dart';

/// Müşteriye gönderilen yatırım sunumu (A4, 4 sayfa).
class YatirimPdf {
  static final NumberFormat _tl =
      NumberFormat.currency(locale: 'tr_TR', symbol: '₺', decimalDigits: 0);

  static const _lacivert = PdfColor.fromInt(0xFF0B1F3A);
  static const _lacivertAcik = PdfColor.fromInt(0xFFE8EEF7);
  static const _kirmizi = PdfColor.fromInt(0xFFC8102E);
  static const _soluk = PdfColor.fromInt(0xFF5B6B82);
  static const _cizgi = PdfColor.fromInt(0xFFE2E8F0);
  static const _acikYazi = PdfColor.fromInt(0xFFB9C6DD);

  static String tl(double v) => _tl.format(v);
  static String yuzde(double v, {int hane = 1}) =>
      '%${v.toStringAsFixed(hane).replaceAll('.', ',')}';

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
            pw.Text(ofis.isEmpty ? 'GAYRİMENKUL DANIŞMANLIĞI' : ofis.toUpperCase(),
                style: _s(8, color: _soluk, bold: true)),
            pw.Text(sayfa, style: _s(8, color: _soluk)),
          ],
        ),
      );

  static pw.Widget _alt(String danisman, String telefon) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(danisman, style: _s(8, color: _soluk)),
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
          pw.Text('Mülkün son değeri', style: _s(8, color: _soluk)),
          pw.SizedBox(width: 12),
          pw.Container(width: 8, height: 8, color: _kirmizi),
          pw.SizedBox(width: 4),
          pw.Text('Toplam net kira', style: _s(8, color: _soluk)),
        ]),
      ],
    );
  }

  static String _senaryoAciklama(Senaryo s) =>
      'Değer ${yuzde(s.degerArtisYuzde)} / yıl\nKira ${yuzde(s.kiraArtisYuzde)} / yıl';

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
  }) async {
    await _yukle();
    final doc = pw.Document(
      title: 'Yatırım sunumu',
      author: danisman.isEmpty ? ofis : danisman,
    );
    final kira = Yatirim.kiraGetirisi(girdi);
    final sonuclar = [for (final s in senaryolar) Yatirim.hesapla(girdi, s)];
    final turAd =
        {'daire': 'Daire', 'arsa': 'Arsa', 'isyeri': 'İşyeri'}[mulk.tur] ?? mulk.tur;
    final islemAd = mulk.islem == 'kiralik' ? 'Kiralık' : 'Satılık';
    final tarihMetin = DateFormat('d MMMM y', 'tr_TR').format(tarih);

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
            pw.Text(ofis.isEmpty ? 'GAYRİMENKUL DANIŞMANLIĞI' : ofis.toUpperCase(),
                style: _s(10, color: _acikYazi, bold: true)),
            pw.Spacer(),
            pw.Container(width: 48, height: 4, color: _kirmizi),
            pw.SizedBox(height: 18),
            pw.Text('YATIRIM SUNUMU', style: _s(11, color: _acikYazi, bold: true)),
            pw.SizedBox(height: 10),
            pw.Text(mulk.baslik.isEmpty ? '$islemAd $turAd' : mulk.baslik,
                style: _s(30, color: PdfColors.white, bold: true, serif: true)),
            pw.SizedBox(height: 10),
            pw.Text(
                '$islemAd $turAd${mulk.konum.isEmpty ? '' : ' · ${mulk.konum}'}',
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
          _ust(ofis, 'Mülk özeti'),
          _baslik('Mülk özeti'),
          pw.Row(children: [
            _kutu('Brüt alan', '${mulk.m2.toStringAsFixed(0)} m²'),
            if (mulk.yapili && mulk.oda > 0) _kutu('Oda', '${mulk.oda}'),
            if (mulk.yapili)
              _kutu('Kat',
                  mulk.toplamKat == null ? '${mulk.kat}' : '${mulk.kat}/${mulk.toplamKat}'),
            if (mulk.yapili) _kutu('Bina yaşı', '${mulk.binaYasi}'),
          ]),
          pw.SizedBox(height: 8),
          pw.Row(children: [
            if (mulk.m2 > 0)
              _kutu('Birim fiyat', '${tl(girdi.alisFiyati / mulk.m2)}/m²'),
            if (mulk.yapili) _kutu('Asansör', mulk.asansor ? 'Var' : 'Yok'),
            if (mulk.yapili) _kutu('Otopark', mulk.otopark ? 'Var' : 'Yok'),
          ]),
          _baslik('Fiyatın piyasadaki konumu'),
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
                      'Bu mülk: ${tl(konum.mulkBirim)}/m²   ·   '
                      'Emsal ortancası: ${tl(konum.medyanBirim!)}/m²   ·   '
                      'Emsal sayısı: ${konum.emsalSayisi}',
                      style: _s(9.5, color: _soluk)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                      'Emsaller, danışmanın son 12 ayda kapattığı benzer işlerden alınmıştır.',
                      style: _s(8.5, color: _soluk)),
                ],
              ],
            ),
          ),
          if (mulk.notlar.trim().isNotEmpty) ...[
            _baslik('Danışman notu'),
            pw.Text(mulk.notlar.trim(), style: _s(10.5)),
          ],
          pw.Spacer(),
          _alt(danisman, telefon),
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
          _ust(ofis, 'Getiri ve senaryolar'),
          _baslik('Kira getirisi (1. yıl)'),
          pw.Row(children: [
            _kutu('Brüt getiri', yuzde(kira.brutYuzde, hane: 2)),
            _kutu('Net getiri', yuzde(kira.netYuzde, hane: 2)),
            _kutu('Geri dönüş',
                kira.geriDonusYili == null ? '-' : '${kira.geriDonusYili!.toStringAsFixed(1).replaceAll('.', ',')} yıl'),
          ]),
          _baslik('${girdi.yil} yıllık senaryolar'),
          pw.TableHelper.fromTextArray(
            headers: ['', 'Varsayım', 'Son değer', 'Net kira', 'Toplam kazanç', 'Yıllık'],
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
              '"Yıllık", son değer ve net kira toplamının yatırılan tutara göre yaklaşık yıllık bileşik getirisidir.',
              style: _s(8, color: _soluk)),
          _baslik('Senaryolara göre toplam değer'),
          _grafik(senaryolar, sonuclar),
          if (sonuclar[orta].ok) ...[
            _baslik('${senaryolar[orta].ad} senaryo: yıl yıl'),
            pw.TableHelper.fromTextArray(
              headers: ['Yıl', 'Tahmini değer', 'Net kira'],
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
          _alt(danisman, telefon),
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
          _ust(ofis, 'Varsayımlar ve riskler'),
          _baslik('Hesapta kullanılan varsayımlar'),
          madde('Alış fiyatı: ${tl(girdi.alisFiyati)}'),
          if (girdi.alisMasrafiYuzde > 0)
            madde('Alım masrafları: ${yuzde(girdi.alisMasrafiYuzde)} (yatırılan tutar: '
                '${tl(girdi.alisFiyati * (1 + girdi.alisMasrafiYuzde / 100))})'),
          madde('Aylık kira (1. yıl): ${tl(girdi.aylikKira)}, aylık gider: ${tl(girdi.aylikGider)} (gider sabit varsayıldı)'),
          madde('Süre: ${girdi.yil} yıl. Değer ve kira artışları yıllık bileşik uygulanmıştır.'),
          madde('Vergiler, finansman maliyeti, boş kalma süresi ve enflasyon hesaba katılmamıştır.'),
          _baslik('Dikkat edilmesi gereken riskler'),
          madde('Piyasa riski: konut ve arsa fiyatları düşebilir veya uzun süre yatay kalabilir.'),
          madde('Likidite riski: mülkü istenen zamanda istenen fiyattan satmak mümkün olmayabilir.'),
          madde('Kira riski: kiracı bulunamayabilir, kira beklenenden düşük veya geç tahsil edilebilir.'),
          madde('Maliyet riski: aidat, bakım, vergi ve harçlar getiriyi azaltabilir.'),
          _baslik('Önemli bilgilendirme'),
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
                pw.Text('Sorularınız için', style: _s(9, color: _acikYazi)),
                pw.SizedBox(height: 4),
                pw.Text(danisman.isEmpty ? (ofis.isEmpty ? 'Danışmanınız' : ofis) : danisman,
                    style: _s(15, color: PdfColors.white, bold: true, serif: true)),
                if (telefon.isNotEmpty)
                  pw.Text(telefon, style: _s(11, color: PdfColors.white)),
              ],
            ),
          ),
          if (imza)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: pw.Text('Emlak Asistan ile hazırlandı',
                  style: _s(8, color: _soluk)),
            ),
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
