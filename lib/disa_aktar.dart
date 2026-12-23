import 'dart:convert';
import 'dart:io';

import 'masaustu_kaydet.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'app_state.dart';
import 'l10n.dart';
import 'models.dart';

/// Portföy ve müşterileri Excel'in doğrudan açtığı iki CSV dosyası olarak paylaşır
/// (UTF-8 BOM, noktalı virgül ayraç: Türkçe Excel'de sütunlar doğru ayrılır).
class DisaAktar {
  static String _hucre(Object? v) {
    final t = '${v ?? ''}'.replaceAll('\r', ' ').replaceAll('\n', ' ');
    return t.contains(';') || t.contains('"') ? '"${t.replaceAll('"', '""')}"' : t;
  }

  static String _tablo(List<String> baslik, List<List<Object?>> satirlar) => '\uFEFF${[
        baslik.map(_hucre).join(';'),
        for (final s in satirlar) s.map(_hucre).join(';'),
      ].join('\r\n')}\r\n';

  /// Telefon metin olarak yazılır; Excel baştaki 0'ı silmesin.
  static String _tel(String t) => t.trim().isEmpty ? '' : '="${t.trim()}"';

  static String _tarih(DateTime? d) =>
      d == null ? '' : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @visibleForTesting
  static String mulkCsv(List<Mulk> l, Map<int, String> sahipAdi) => _tablo(
        L.t('aktar.mulk_basliklar').split(';'),
        [
          for (final m in l)
            [
              m.baslik,
              mulkTurleri[m.tur] ?? m.tur,
              L.t(m.islem == 'kiralik' ? 'ortak.kiralik' : 'ortak.satilik'),
              {'aktif': L.t('portfolio.aktif'), 'satildi': L.t('portfolio.satildi'), 'kiralandi': L.t('portfolio.kiralandi'), 'pasif': L.t('portfolio.pasif')}[m.durum] ?? m.durum,
              m.fiyat.toStringAsFixed(0),
              m.m2.toStringAsFixed(0),
              m.oda,
              m.il,
              m.ilce,
              m.mahalle,
              m.ada,
              m.parsel,
              sahipAdi[m.sahipMusteriId] ?? '',
              _tarih(m.yetkiBitis),
              _tarih(m.olusturma),
              m.kapanisFiyat?.toStringAsFixed(0) ?? '',
              m.notlar,
            ],
        ],
      );

  @visibleForTesting
  static String musteriCsv(List<Musteri> l) => _tablo(
        L.t('aktar.musteri_basliklar').split(';'),
        [
          for (final k in l)
            [k.ad, _tel(k.telefon), musteriTurleri[k.tur] ?? k.tur, asamalar[k.asama] ?? k.asama, k.kaynak, _tarih(k.olusturma), k.notlar],
        ],
      );

  static Future<void> paylas(AppState s) async {
    final klasor = await getTemporaryDirectory();
    final sahip = {for (final k in s.musteriler) if (k.id != null) k.id!: k.ad};
    final mulk = File('${klasor.path}/CompassPro-portfoy.csv');
    final musteri = File('${klasor.path}/CompassPro-musteriler.csv');
    await mulk.writeAsString(mulkCsv(s.mulkler, sahip), encoding: utf8);
    await musteri.writeAsString(musteriCsv(s.musteriler), encoding: utf8);
    if (MasaustuKaydet.gerekli) {
      // İki dosya: biri kaydedilip açılmadan önce diğeri de kaydedilir.
      await MasaustuKaydet.kaydet(await mulk.readAsBytes(), 'CompassPro-portfoy.csv', ac: false);
      await MasaustuKaydet.kaydet(await musteri.readAsBytes(), 'CompassPro-musteriler.csv', ac: false);
      return;
    }
    await Share.shareXFiles([
      XFile(mulk.path, mimeType: 'text/csv'),
      XFile(musteri.path, mimeType: 'text/csv'),
    ], text: L.t('aktar.buton'));
  }
}
