import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Ana ekranın üstündeki dil düğmesi: seçili dilin adını gösterir, dokununca dil listesini açar.
class DilDugmesi extends StatelessWidget {
  const DilDugmesi({super.key});

  @override
  Widget build(BuildContext context) {
    final su = L.bilgi(L.kod);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Semantics(
        button: true,
        label: L.t('dil.sec'),
        child: TextButton.icon(
          onPressed: () => dilSec(context),
          icon: const Icon(Icons.language_rounded, size: 20),
          label: Text(su.yerelAd),
          style: TextButton.styleFrom(
            foregroundColor: Renk.lacivert,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
  }
}

/// Dil listesini alttan açar; seçilen dil hemen uygulanır ve hatırlanır.
Future<void> dilSec(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('dil.sec'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                for (final d in kDiller)
                  ListTile(
                    // Her dil kendi yazı yönünde gösterilir (ör. Arapça sağdan sola).
                    title: Directionality(
                      textDirection: d.sagdanSola ? TextDirection.rtl : TextDirection.ltr,
                      child: Text(d.yerelAd),
                    ),
                    trailing: d.kod == L.kod
                        ? const Icon(Icons.check_rounded, color: Renk.lacivert)
                        : null,
                    selected: d.kod == L.kod,
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      await L.sec(d.kod);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// PDF'in hangi dilde hazırlanacağını sordurur (uygulama dilinden bağımsız). Vazgeçilirse null.
Future<String?> pdfDiliSor(BuildContext context) async {
  final varsayilan = L.pdfVarsayilan();
  final secilen = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('dil.pdf_dili'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(L.t('dil.pdf_dili_aciklama'),
                  style: const TextStyle(color: Renk.soluk, fontSize: 13, height: 1.4)),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                for (final d in L.pdfDilleri)
                  ListTile(
                    title: Text(d.yerelAd),
                    trailing: d.kod == varsayilan
                        ? const Icon(Icons.check_rounded, color: Renk.lacivert)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(d.kod),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  if (secilen == null) return null;
  await L.pdfSec(secilen);
  return secilen;
}
