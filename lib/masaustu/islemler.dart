import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../ilan_metni.dart';
import '../l10n.dart';
import '../models.dart';
import '../sahip_raporu.dart';
import '../screens/dil_menusu.dart';
import '../services/pdf_service.dart';
import '../sozlesmeler.dart';
import '../tabela.dart';
import '../widgets.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart';

/// Mülk için tek dokunuşla yapılan işler (masaüstü sayfaları ortak kullanır).
class MulkIslem {
  static Future<void> sunumPdf(BuildContext context, AppState s, Mulk m) async {
    if (await pdfDiliSor(context) == null || !context.mounted) return;
    try {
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
    }
  }

  static Future<void> ilanMetni(BuildContext context, AppState s, Mulk m) async {
    try {
      final t = IlanMetni.olustur(
        m,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        imza: !s.isPro,
        yetkiNo: s.yetkiNo,
      );
      // Windows'ta paylaş penceresi yerine panoya kopyalanır; WhatsApp Web, e-posta vb. yapıştırılır.
      await Clipboard.setData(ClipboardData(text: t));
      if (context.mounted) snack(context, L.t('masaustu.ilan_kopyalandi'));
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
    }
  }

  static Future<void> tabela(BuildContext context, AppState s, Mulk m) => Tabela.paylas(context, s, m);
  static Future<void> sozlesme(BuildContext context, Mulk m) async {
    if (!AgMotor.ornek.yetkili(Yetki.sozlesme)) return snack(context, L.t('ag.yetki_yok'));
    await sozlesmeSec(context, m);
  }

  static Future<void> sahipRaporu(BuildContext context, AppState s, Mulk m) => SahipRaporu.paylas(context, s, m);
}
