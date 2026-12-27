import 'package:flutter/material.dart';

import 'ulke.dart';
import 'app_state.dart';
import 'doviz.dart';
import 'l10n.dart';
import 'models.dart';
import 'services/pdf_service.dart';
import 'widgets.dart';

/// Müşterinin kartında kayıtlı dil ve dövizle, soru sormadan sunum PDF'i hazırlayıp paylaşır.
/// Müşteride dil/döviz boşsa varsayılanlar kullanılır.
Future<void> musteriyeSunum(BuildContext context, AppState s, Mulk m, Musteri k) async {
  final dil = L.sunumDilKodlari.contains(k.dil) ? k.dil : L.sunumVarsayilan();
  final eskiDoviz = Doviz.secili;
  if (Doviz.birimler.contains(k.doviz)) Doviz.secili = k.doviz;
  try {
    await L.pdfSec(dil);
    await L.pdfIcinCalistir(() async {
      final b = await PdfService.propertyPdfBytes(
        mulk: m,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        imza: !s.isPro,
        yetkiNo: s.yetkiNo,
      );
      await PdfService.shareBytes(b, L.p('portfolio.sunum_baslik', {'baslik': m.baslik}), text: m.baslik);
    });
  } catch (e) {
    if (context.mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
  } finally {
    // Müşteriye özel döviz yalnızca bu sunum içindir; genel seçim değişmez.
    Doviz.secili = eskiDoviz;
  }
}

/// Müşteri formu için dil seçenekleri: boş = otomatik.
Map<String, String> get sunumDilSecenekleri => {
      '': L.t('musteri_sunum.otomatik'),
      for (final d in L.sunumDilleri) d.kod: d.yerelAd,
    };

/// Müşteri formu için döviz seçenekleri: boş = genel seçim.
Map<String, String> get sunumDovizSecenekleri => {
      '': L.t('musteri_sunum.otomatik'),
      for (final k in Doviz.birimler) k: k == Para.kod ? Para.simge : '${Doviz.simgeler[k]} $k',
    };
