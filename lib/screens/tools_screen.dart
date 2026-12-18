import 'package:flutter/material.dart';

import '../theme.dart';
import '../ui.dart';
import 'calculators_screen.dart';
import 'kfe_screen.dart';
import 'map_screen.dart';
import 'valuation_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget arac(IconData icon, String baslik, String aciklama, Widget hedef) =>
        Kart(
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => hedef)),
          child: Row(
            children: [
              SimgeRozet(icon, boyut: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(baslik,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(aciklama,
                        style:
                            const TextStyle(color: Renk.soluk, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Renk.soluk),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Araçlar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          arac(Icons.analytics_outlined, 'Hızlı değerleme',
              'Emsallerden fiyat aralığı, güven puanı ve açıklama',
              const ValuationScreen()),
          arac(Icons.map_outlined, 'Harita ve çevre analizi',
              'Noktayı seç, çevredeki emsalleri ve portföyünü gör',
              const MapScreen()),
          arac(Icons.trending_up, 'Konut fiyat trendi',
              'TCMB Konut Fiyat Endeksi: Türkiye ve bölgeler',
              const KfeScreen()),
          arac(Icons.calculate_outlined, 'Hesaplayıcılar',
              'Komisyon, kira getirisi, kapora', const CalculatorsScreen()),
        ],
      ),
    );
  }
}
