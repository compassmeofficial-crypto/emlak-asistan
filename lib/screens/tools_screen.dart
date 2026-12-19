import '../foto_baslik.dart';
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
    Widget arac(IconData icon, String baslik, String aciklama, Widget hedef,
            Color renk, Color renk2) =>
        Kart(
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => hedef)),
          child: Row(
            children: [
              _RenkliRozet(icon: icon, renk: renk, renk2: renk2),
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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const FotoBaslik(
            foto: 'photo-1603901622056-0a5bee231395',
            metin: 'Hesapla, karşılaştır, kararını ver',
            simge: Icons.calculate_rounded,
            renk: Color(0xFFE8604C),
            renk2: Color(0xFFFF9A6B),
            yatay: 0,
          ),
          arac(Icons.analytics_rounded, 'Hızlı değerleme',
              'Emsallerden fiyat aralığı, güven puanı ve açıklama',
              const ValuationScreen(), Color(0xFF2F7BEA), Color(0xFF5AA7FF)),
          arac(Icons.map_rounded, 'Harita ve çevre analizi',
              'Noktayı seç, çevredeki emsalleri ve portföyünü gör',
              const MapScreen(), Color(0xFF0FA38A), Color(0xFF3CD3B0)),
          arac(Icons.trending_up_rounded, 'Konut fiyat trendi',
              'TCMB Konut Fiyat Endeksi: Türkiye ve bölgeler',
              const KfeScreen(), Color(0xFF7B5CE0), Color(0xFFA98BFF)),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text('HESAPLAYICILAR',
                style: TextStyle(fontSize: 12, letterSpacing: 1.6, fontWeight: FontWeight.w600, color: Renk.soluk)),
          ),
          arac(Icons.account_balance_rounded, 'Kredi ve taksit',
              'Konut kredisi: aylık taksit, toplam faiz',
              const CalculatorsScreen(baslangic: 3), Color(0xFFE8604C), Color(0xFFFF9A6B)),
          arac(Icons.receipt_long_rounded, 'Tapu harcı ve masraf',
              'Alıcı ve satıcı için harç ve toplam masraf',
              const CalculatorsScreen(baslangic: 4), Color(0xFFF2A516), Color(0xFFFFD04A)),
          arac(Icons.handshake_rounded, 'Komisyon',
              'Satış veya kira komisyonu ve KDV',
              const CalculatorsScreen(baslangic: 0), Color(0xFFE0457B), Color(0xFFFF7FA8)),
          arac(Icons.square_foot_rounded, 'Alan ve birim fiyat',
              'Dönüm, hektar, m²; net-brüt; m² fiyatı ve pazarlık',
              const CalculatorsScreen(baslangic: 5), Color(0xFF14A7C9), Color(0xFF55D6F0)),
          arac(Icons.calculate_rounded, 'Tüm hesaplayıcılar',
              'Kira getirisi, kapora, kira artışı ve diğerleri',
              const CalculatorsScreen(), Color(0xFF3B4A8C), Color(0xFF6F80D6)),
        ],
      ),
    );
  }
}

/// Araç satırı için renkli, degradeli, gölgeli simge kutusu.
class _RenkliRozet extends StatelessWidget {
  const _RenkliRozet({required this.icon, required this.renk, required this.renk2});
  final IconData icon;
  final Color renk, renk2;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [renk2, renk],
        ),
        boxShadow: [
          BoxShadow(
            color: renk.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 26),
    );
  }
}
