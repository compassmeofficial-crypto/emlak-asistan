import '../l10n.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// PDF'lerin altındaki imza bloğu.
///
/// Ücretsiz planda: küçük Compass Pro logosu ve "Compass Pro ile hazırlandı".
/// Pro planda: logo yerine kullanıcının profilde girdiği şirket bilgileri.
class PdfImza {
  static String get yazi => L.p('pdf_imza.compass_pro_ile_hazirlandi');
  static Uint8List? _logo;

  static Future<Uint8List> _logoBayt() async =>
      _logo ??= (await rootBundle.load('assets/logo/amblem_kucuk.png')).buffer.asUint8List();

  /// Pro blokta gösterilecek satırlar: önce ofis, sonra ad ve telefon. Boş olanlar atlanır.
  static List<String> sirketSatirlari(String danisman, String ofis, String telefon) {
    final alt = [danisman, telefon].where((e) => e.trim().isNotEmpty).map((e) => e.trim()).join(' · ');
    return [
      if (ofis.trim().isNotEmpty) ofis.trim(),
      if (alt.isNotEmpty) alt,
    ];
  }

  /// [ucretsiz] true ise Compass Pro logosu, false ise şirket bilgileri.
  static Future<pw.Widget> blok({
    required bool ucretsiz,
    required String danisman,
    required String ofis,
    required String telefon,
    required pw.TextStyle normal,
    required pw.TextStyle kalin,
  }) async {
    final cizgi = pw.Container(height: 0.6, color: PdfColors.grey400);
    if (ucretsiz) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          cizgi,
          pw.SizedBox(height: 6),
          pw.Row(children: [
            pw.Image(pw.MemoryImage(await _logoBayt()), height: 18),
            pw.SizedBox(width: 6),
            pw.Text(yazi, style: normal),
          ]),
        ]),
      );
    }
    final satirlar = sirketSatirlari(danisman, ofis, telefon);
    if (satirlar.isEmpty) return pw.SizedBox();
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        cizgi,
        pw.SizedBox(height: 6),
        for (var i = 0; i < satirlar.length; i++)
          pw.Text(satirlar[i], style: i == 0 && ofis.trim().isNotEmpty ? kalin : normal),
      ]),
    );
  }
}
