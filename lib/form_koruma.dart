import 'package:flutter/material.dart';

import 'gunluk.dart';
import 'l10n.dart';
import 'widgets.dart';

/// Kaydı yazar; yazılamazsa (ör. telefonun hafızası dolu) kullanıcıya söyler ve false döner.
Future<bool> kaydetVeyaUyar(BuildContext context, Future<void> Function() yaz) async {
  try {
    await yaz();
    return true;
  } catch (e, st) {
    Gunluk.yaz('HATA kayıt yazılamadı: ${e.runtimeType}\n$st');
    // Alt şerit değil pencere: randevu formu gibi alttan açılan sayfaların arkasında kalmasın.
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(L.t('form.kaydedilemedi')),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(L.t('tel.tamam')))],
        ),
      );
    }
    return false;
  }
}

/// Kayıt formları: kaydedilmemiş değişiklik sormadan atılmaz, Kaydet'e çift dokunmak iki kayıt açmaz,
/// kayıt yazılamazsa form açık kalır ve uyarı çıkar.
mixin FormKoruma<T extends StatefulWidget> on State<T> {
  /// Formun şu anki içeriği; ilk hâlinden farklıysa çıkarken sorulur.
  String formIcerigi();

  String? _ilk;
  bool _kaydediliyor = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ilk ??= formIcerigi();
  }

  Future<void> korumaliKaydet(Future<void> Function() kaydet) async {
    if (_kaydediliyor) return;
    _kaydediliyor = true;
    await kaydetVeyaUyar(context, kaydet);
    _kaydediliyor = false;
  }

  Widget cikisiKoru(Widget form) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (cikti, _) async {
          if (cikti || _kaydediliyor) return;
          if (formIcerigi() != _ilk && !await confirm(context, L.t('form.cikilsin_mi'), okLabel: L.t('form.cik'))) return;
          if (mounted) Navigator.pop(context);
        },
        child: form,
      );
}
