import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/billing.dart';
import '../widgets.dart';

/// Pro abonelik ekranı. [reason] sınır mesajını gösterir.
Future<void> showPaywall(BuildContext context, {String? reason}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pro', style: Theme.of(context).textTheme.headlineSmall),
            if (reason != null) ...[
              const SizedBox(height: 8),
              Text(reason!),
            ],
            const SizedBox(height: 12),
            const Text('• Sınırsız mülk ve müşteri\n'
                '• Sınırsız değerleme\n'
                '• Sunum PDF\'inde uygulama imzası olmaz\n'
                '• Veritabanı yedeği'),
            const SizedBox(height: 16),
            if (!billing.available)
              const Text('Abonelik ürünleri şu an yüklenemedi. Uygulamanın Google Play '
                  'üzerinden kurulduğundan ve internete bağlı olduğunuzdan emin olun.')
            else if (billing.products.isEmpty)
              const Text('Abonelik ürünleri bulunamadı.')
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
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            TextButton(
              onPressed: () async {
                await billing.restore();
                if (context.mounted) snack(context, 'Satın alımlar kontrol ediliyor.');
              },
              child: const Text('Satın alımları geri yükle'),
            ),
          ],
        ),
      ),
    );
  }
}
