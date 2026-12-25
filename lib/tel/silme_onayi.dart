import 'package:flutter/material.dart';

import '../l10n.dart';
import 'tel_istemci.dart';

/// Bilgisayardan toplu silme gelince sorar. Kullanıcı seçmeden kapanmaz; silme hiçbir zaman kendiliğinden olmaz.
Future<void> topluSilmeSorusu(BuildContext context, TelIstemci t) async {
  final n = t.silmeOnayi;
  if (n == null) return;
  final sil = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(L.t('tel.silme_baslik')),
        content: SingleChildScrollView(
          child: Text(L.t('tel.silme_metin', {'c': n.musteri, 'm': n.mulk, 'r': n.randevu})),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('tel.silme_sil'))),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: Text(L.t('tel.silme_kalsin'))),
        ],
      ),
    ),
  );
  if (sil == null) return;
  await (sil ? t.silmeyiOnayla() : t.silmeyiReddet());
}
