import 'package:flutter/material.dart';

import 'theme.dart';
import 'ui.dart';

/// Bugün ekranının üstünde, yedek yoksa ya da eskiyse çıkan uyarı.
class YedekUyarisi extends StatelessWidget {
  const YedekUyarisi({super.key, required this.durum, required this.onYedekle});

  /// "Hiç yedek alınmadı" gibi kısa durum metni.
  final String durum;
  final VoidCallback onYedekle;

  @override
  Widget build(BuildContext context) => Kart(
        color: Renk.kirmiziAcik,
        onTap: onYedekle,
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Renk.kirmizi, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Verileriniz yalnızca bu telefonda',
                      style: TextStyle(fontWeight: FontWeight.w800, color: Renk.kirmizi)),
                  const SizedBox(height: 2),
                  Text('$durum. Uygulamayı silerseniz ya da telefonu kaybederseniz '
                      'mülk ve müşterileriniz gider. Yedek alın.',
                      style: const TextStyle(fontSize: 13, color: Renk.lacivert)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: onYedekle, child: const Text('Yedek al')),
          ],
        ),
      );
}
