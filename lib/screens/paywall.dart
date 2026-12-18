import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../plan.dart';
import '../services/billing.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';

/// Pro abonelik ekranı. [reason] sınır mesajını gösterir.
Future<void> showPaywall(BuildContext context, {String? reason}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Renk.zemin,
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
    builder: (ctx) => _Paywall(reason: reason),
  );
}

class _Paywall extends StatelessWidget {
  const _Paywall({this.reason});
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingService>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Pro', style: Yazi.baslik),
                const SizedBox(width: 10),
                const Hap('Profesyonel plan', ton: HapTonu.kirmizi),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Sınırları kaldırın, müşteriye giden çıktıda sadece sizin adınız olsun.',
              style: TextStyle(color: Renk.soluk, height: 1.4),
            ),
            if (reason != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Renk.kirmiziAcik,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 18, color: Renk.kirmizi),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(reason!,
                          style: const TextStyle(color: Renk.kirmizi, height: 1.35)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const _Karsilastirma(),
            const SizedBox(height: 18),
            if (!billing.available)
              const Text(
                'Abonelik ürünleri şu an yüklenemedi. Uygulamanın Google Play '
                'üzerinden kurulduğundan ve internete bağlı olduğunuzdan emin olun.',
                style: TextStyle(color: Renk.soluk, height: 1.4),
              )
            else if (billing.products.isEmpty)
              const Text('Abonelik ürünleri bulunamadı.',
                  style: TextStyle(color: Renk.soluk))
            else
              for (final p in billing.products)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        await billing.buy(p);
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: Text('${p.title.split(' (').first} · ${p.price}'),
                    ),
                  ),
                ),
            if (billing.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(billing.error!,
                    style: const TextStyle(color: Renk.kirmizi)),
              ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () async {
                  await billing.restore();
                  if (context.mounted) snack(context, 'Satın alımlar kontrol ediliyor.');
                },
                child: const Text('Satın alımları geri yükle'),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Abonelik Google Play hesabınızdan istediğiniz zaman iptal edilebilir. '
              'Fiyat ve yenileme koşulları satın alma ekranında gösterilir.',
              style: TextStyle(color: Renk.soluk, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ücretsiz ve Pro planı yan yana gösteren tablo.
class _Karsilastirma extends StatelessWidget {
  const _Karsilastirma();

  @override
  Widget build(BuildContext context) {
    final satirlar = planSatirlari();
    return Kart(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Renk.lacivert,
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: const Row(
              children: [
                Expanded(flex: 5, child: SizedBox()),
                Expanded(
                    flex: 4,
                    child: Text('Ücretsiz',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                            fontSize: 13))),
                Expanded(
                    flex: 4,
                    child: Text('Pro',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14))),
              ],
            ),
          ),
          for (var i = 0; i < satirlar.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: i.isOdd ? Renk.notrAcik.withOpacity(0.5) : Colors.transparent,
                borderRadius: i == satirlar.length - 1
                    ? const BorderRadius.vertical(bottom: Radius.circular(15))
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(satirlar[i].ozellik,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Renk.lacivert,
                            fontSize: 13)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(satirlar[i].ucretsiz,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Renk.soluk, fontSize: 13)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(satirlar[i].pro,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Renk.kirmizi,
                            fontWeight: FontWeight.w800,
                            fontSize: 13)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
