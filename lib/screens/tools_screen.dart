import 'package:flutter/material.dart';

import 'calculators_screen.dart';
import 'map_screen.dart';
import 'valuation_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Araçlar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.analytics_outlined),
              title: const Text('Hızlı değerleme'),
              subtitle: const Text(
                  'Emsallerden fiyat aralığı, güven puanı ve açıklama'),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const ValuationScreen())),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Harita ve çevre analizi'),
              subtitle: const Text(
                  'Noktayı seç, çevredeki emsalleri ve portföyünü gör'),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const MapScreen())),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.calculate_outlined),
              title: const Text('Hesaplayıcılar'),
              subtitle: const Text('Komisyon, kira getirisi, kapora'),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CalculatorsScreen())),
            ),
          ),
        ],
      ),
    );
  }
}
