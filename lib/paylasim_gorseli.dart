import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'masaustu_kaydet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'doviz.dart';
import 'foto.dart';
import 'ilan_metni.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';

/// Instagram hikâyesi / WhatsApp durumu için 1080x1920 mülk görseli.
/// İlk fotoğraf arka plana yayılır; altta başlık, fiyat, ölçüler ve iletişim bilgisi durur.
class PaylasimGorseli {
  static const genislik = 1080.0, yukseklik = 1920.0;
  static const _altin = Color(0xFFE9B94E);
  static const _lacivert = Color(0xFF0B1F3A);

  static Future<ui.Image?> _resim(Uint8List b) async {
    try {
      final codec = await ui.instantiateImageCodec(b);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  static double _yaz(Canvas c, String metin, double x, double y, double genis,
      {double boy = 40, Color renk = Colors.white, bool kalin = false, bool serif = false, int satir = 2}) {
    if (metin.trim().isEmpty) return y;
    final tp = TextPainter(
      text: TextSpan(
        text: metin,
        style: TextStyle(
          color: renk,
          fontSize: boy,
          height: 1.2,
          fontWeight: kalin ? FontWeight.w700 : FontWeight.w400,
          fontFamily: serif ? Yazi.serif : 'DejaVu',
          shadows: const [Shadow(color: Color(0x99000000), blurRadius: 12)],
        ),
      ),
      textDirection: L.yon,
      textAlign: L.yon == TextDirection.rtl ? TextAlign.right : TextAlign.left,
      maxLines: satir,
      ellipsis: '…',
    )..layout(maxWidth: genis);
    tp.paint(c, Offset(x, y));
    return y + tp.height;
  }

  /// PNG baytları.
  static Future<Uint8List> olustur(
    Mulk m, {
    required String danisman,
    required String ofis,
    required String telefon,
    required String yetkiNo,
    required bool imza,
  }) async {
    final kayit = ui.PictureRecorder();
    final c = Canvas(kayit);
    const alan = Rect.fromLTWH(0, 0, genislik, yukseklik);

    // Arka plan: ilk fotoğraf (kırparak kapla) ya da lacivert degrade.
    ui.Image? foto;
    if (FotoDeposu.destekli && m.fotolar.isNotEmpty) {
      try {
        final f = await FotoDeposu.dosya(m.fotolar.first.ad);
        if (await f.exists()) foto = await _resim(await f.readAsBytes());
      } catch (_) {}
    }
    if (foto != null) {
      final src = Size(foto.width.toDouble(), foto.height.toDouble());
      final fit = applyBoxFit(BoxFit.cover, src, alan.size);
      final kaynak = Alignment.center.inscribe(fit.source, Offset.zero & src);
      c.drawImageRect(foto, kaynak, alan, Paint()..filterQuality = FilterQuality.high);
    } else {
      c.drawRect(
          alan,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF14336A), _lacivert],
            ).createShader(alan));
      final amblem = await _resim((await rootBundle.load('assets/logo/amblem_ikon.png')).buffer.asUint8List());
      if (amblem != null) {
        const r = Rect.fromLTWH(290, 420, 500, 537);
        c.drawImageRect(amblem, Offset.zero & Size(amblem.width.toDouble(), amblem.height.toDouble()), r,
            Paint()..color = const Color(0x55FFFFFF));
      }
    }
    // Yazılar okunsun diye üstte ve altta koyulaşan perde.
    c.drawRect(
        alan,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.18, 0.45, 1],
            colors: [Color(0x99000000), Color(0x00000000), Color(0x33000000), Color(0xF20B1F3A)],
          ).createShader(alan));

    const kenar = 72.0;
    const genis = genislik - 2 * kenar;
    final kiralik = m.islem == 'kiralik';

    // Üstte işlem etiketi.
    final etiket = TextPainter(
      text: TextSpan(
        text: (kiralik ? L.t('ortak.kiralik') : L.t('ortak.satilik')).toUpperCase(),
        style: const TextStyle(color: _lacivert, fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: 3, fontFamily: 'DejaVu'),
      ),
      textDirection: L.yon,
    )..layout();
    final etiketKutu = RRect.fromRectAndRadius(
        Rect.fromLTWH(kenar, 120, etiket.width + 56, etiket.height + 28), const Radius.circular(40));
    c.drawRRect(etiketKutu, Paint()..color = _altin);
    etiket.paint(c, Offset(kenar + 28, 134));

    // Alt blok: önce yüksekliği bilinmediği için aşağıdan yukarı sabit bir başlangıç kullanılır.
    // Döviz satırı ve vatandaşlık rozeti varsa blok yukarıdan başlar ki alt kenara taşmasın.
    final doviz = Doviz.karsilik(m.fiyat);
    final rozetVar = doviz != null && Doviz.vatandasligaUygun(m.fiyat, m.islem);
    var y = yukseklik - 760 - (doviz == null ? 0 : 70) - (rozetVar ? 80 : 0);
    y = _yaz(c, m.baslik, kenar, y, genis, boy: 66, kalin: true, serif: true);
    y += 14;
    y = _yaz(c, m.konum, kenar, y, genis, boy: 38, renk: const Color(0xFFD5DEEC), satir: 1);
    y += 28;
    y = _yaz(c, '${IlanMetni.tlMetin(m.fiyat)}${kiralik ? L.t('ortak.her_ay') : ''}', kenar, y, genis,
        boy: 92, kalin: true, renk: _altin, serif: true, satir: 1);
    if (doviz != null) {
      y += 4;
      y = _yaz(c, doviz, kenar, y, genis, boy: 44, renk: const Color(0xFFF5DC9E), satir: 1);
      if (rozetVar) {
        y += 16;
        final rozet = TextPainter(
          text: TextSpan(
            text: L.t('doviz.vatandaslik'),
            style: const TextStyle(color: _lacivert, fontSize: 32, fontWeight: FontWeight.w700, fontFamily: 'DejaVu'),
          ),
          textDirection: L.yon,
        )..layout(maxWidth: genis - 48);
        c.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(kenar, y, rozet.width + 48, rozet.height + 20),
                const Radius.circular(30)),
            Paint()..color = _altin);
        rozet.paint(c, Offset(kenar + 24, y + 10));
        y += rozet.height + 20;
      }
    }
    y += 18;
    final olcu = <String>[
      if (m.m2 > 0) '${m.m2.toStringAsFixed(0)} m²',
      if (m.yapili && m.oda > 0) L.t('models.n_oda', {'n': m.oda}),
      if (m.yapili) L.t('ilan_metni.kat_n', {'n': m.kat}),
    ].join('  ·  ');
    y = _yaz(c, olcu, kenar, y, genis, boy: 40, satir: 1);
    y += 40;
    c.drawRect(Rect.fromLTWH(kenar, y, 120, 5), Paint()..color = _altin);
    y += 34;
    final kim = [danisman, ofis].where((e) => e.trim().isNotEmpty).join(' · ');
    y = _yaz(c, kim, kenar, y, genis, boy: 40, kalin: true, satir: 1);
    y += 6;
    y = _yaz(c, telefon, kenar, y, genis, boy: 40, renk: const Color(0xFFD5DEEC), satir: 1);
    if (yetkiNo.trim().isNotEmpty) {
      y += 6;
      _yaz(c, L.t('belge.yetki_no_n', {'no': yetkiNo.trim()}), kenar, y, genis,
          boy: 28, renk: const Color(0xFFB9C6DD), satir: 1);
    }
    if (imza) {
      _yaz(c, IlanMetni.imzaMetni, kenar, yukseklik - 110, genis,
          boy: 28, renk: const Color(0xFFB9C6DD), satir: 1);
    }

    final resim = await kayit.endRecording().toImage(genislik.toInt(), yukseklik.toInt());
    final b = await resim.toByteData(format: ui.ImageByteFormat.png);
    resim.dispose();
    return b!.buffer.asUint8List();
  }

  /// Görseli oluşturup paylaşım menüsünü açar.
  static Future<void> paylas(
    Mulk m, {
    required String danisman,
    required String ofis,
    required String telefon,
    required String yetkiNo,
    required bool imza,
    String? metin,
  }) async {
    final b = await olustur(m, danisman: danisman, ofis: ofis, telefon: telefon, yetkiNo: yetkiNo, imza: imza);
    if (MasaustuKaydet.gerekli) {
      await MasaustuKaydet.kaydet(b, 'compass_pro_${m.id ?? 0}.png');
      return;
    }
    final dosya = File('${(await getTemporaryDirectory()).path}/compass_pro_${m.id ?? 0}.png');
    await dosya.writeAsBytes(b);
    await Share.shareXFiles([XFile(dosya.path, mimeType: 'image/png')], text: metin ?? m.baslik);
  }
}
