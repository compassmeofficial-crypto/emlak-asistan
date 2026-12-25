import 'package:flutter/material.dart';

import 'l10n.dart';

/// Açılışta gösterilen iki pencere: ilk açılışta saklama bilgisi, sonraki girişlerde yedek sorusu.
class YedekUyari {
  static Widget _baslik(BuildContext ctx, String metin) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(metin)),
          IconButton(
            tooltip: L.t('yedekuyari.kapat'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(ctx, false),
          ),
        ],
      );

  /// İlk açılış: fotoğraf ve videoların nerede saklandığını anlatır.
  static Future<void> bilgi(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: _baslik(ctx, L.t('yedekuyari.ilk_baslik')),
          content: SingleChildScrollView(child: Text(L.t('yedekuyari.ilk_metin'))),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('yedekuyari.anladim'))),
          ],
        ),
      );

  /// Açılışta (kayıt var, yedek yok ya da eskiyse): yedek almak ister misiniz? Yalnızca "Evet" true döner;
  /// "Hayır", çarpı ya da pencerenin dışına dokunmak kapatır.
  static Future<bool> sor(BuildContext context) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: _baslik(ctx, L.t('yedekuyari.sor_baslik')),
        content: Text(L.t('yedekuyari.sor_metin')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('yedekuyari.hayir'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('yedekuyari.evet'))),
        ],
      ),
    );
    return r ?? false;
  }
}
