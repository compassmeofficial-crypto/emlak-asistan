import 'kira_screen.dart';
import 'toplu_mesaj_screen.dart';
import '../l10n.dart';
import '../foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../rota.dart';

import '../theme.dart';
import '../ulke.dart';
import '../ui.dart';
import 'calculators_screen.dart';
import 'gelir_screen.dart';
import 'map_screen.dart';
import 'valuation_screen.dart';
import 'kentsel_donusum_screen.dart';
import 'piyasa_screen.dart';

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
                            TextStyle(color: Renk.soluk, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Renk.soluk),
            ],
          ),
        );

    Widget bolum(String metin) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text(metin,
              style: TextStyle(fontSize: 12, letterSpacing: 1.6, fontWeight: FontWeight.w600, color: Renk.soluk)),
        );

    final hesapla = ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        FotoBaslik(
          foto: 'photo-1603901622056-0a5bee231395',
          metin: L.t('tools.hesapla_kiyasla_karar_ver'),
          simge: Icons.calculate_rounded,
          renk: Color(0xFFE8604C),
          renk2: Color(0xFFFF9A6B),
          yatay: 0,
        ),
        if (!Ulke.ispanya) arac(Icons.location_city_rounded, L.t('donusum.baslik'), L.t('donusum.aciklama'),
            const KentselDonusumScreen(), Color(0xFF8E5CE0), Color(0xFFB892FF)),
        arac(Icons.trending_up_rounded, L.t('calculators.kira_artisi'), L.t('piyasa.kira_arac'),
            const CalculatorsScreen(baslangic: 7), Color(0xFFE8604C), Color(0xFFFF9A6B)),
        arac(Icons.account_balance_rounded, L.t('tools.kredi_ve_taksit'),
            L.t('tools.konut_kredisi_aylik_taksit_toplam'),
            const CalculatorsScreen(baslangic: 3), Color(0xFF2F7BEA), Color(0xFF5AA7FF)),
        arac(Icons.receipt_long_rounded, L.t('tools.tapu_harci_ve_masraf'),
            L.t('tools.alici_ve_satici_icin_harc'),
            const CalculatorsScreen(baslangic: 4), Color(0xFFF2A516), Color(0xFFFFD04A)),
        arac(Icons.handshake_rounded, L.t('tools.komisyon'),
            L.t('tools.satis_veya_kira_komisyonu_ve'),
            const CalculatorsScreen(baslangic: 0), Color(0xFFE0457B), Color(0xFFFF7FA8)),
        arac(Icons.square_foot_rounded, L.t('tools.alan_ve_birim_fiyat'),
            L.t('tools.donum_hektar_m2_net_brut'),
            const CalculatorsScreen(baslangic: 5), Color(0xFF14A7C9), Color(0xFF55D6F0)),
        arac(Icons.calculate_rounded, L.t('tools.tum_hesaplayicilar'),
            L.t('tools.kira_getirisi_kapora_kira_artisi'),
            const CalculatorsScreen(), Color(0xFF3B4A8C), Color(0xFF6F80D6)),
      ],
    );

    final saha = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Kart(
          onTap: () => Rota.goster(context, context.read<AppState>(), DateTime.now()),
          child: Row(children: [
            const _RenkliRozet(icon: Icons.route_rounded, renk: Color(0xFF2F7BEA), renk2: Color(0xFF5AA7FF)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(L.t('rota.baslik'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text(L.t('rota.arac'), style: TextStyle(color: Renk.soluk, fontSize: 13)),
              ]),
            ),
            Icon(Icons.chevron_right, color: Renk.soluk),
          ]),
        ),
        arac(Icons.analytics_rounded, L.t('tools.hizli_degerleme'),
            L.t('tools.emsallerden_fiyat_araligi_guven_pu'),
            const ValuationScreen(), Color(0xFF0FA38A), Color(0xFF3CD3B0)),
        arac(Icons.map_rounded, L.t('tools.harita_ve_cevre_analizi'),
            L.t('tools.noktayi_sec_cevredeki_emsalleri_ve'),
            const MapScreen(), Color(0xFF14A7C9), Color(0xFF55D6F0)),
        arac(Icons.payments_rounded, L.t('gelir.baslik'), L.t('gelir.aciklama_arac'),
            const GelirScreen(), Color(0xFF1E9E5A), Color(0xFF4CD18A)),
        arac(Icons.key_rounded, L.t('kira.baslik'), L.t('kira.arac'),
            const KiraScreen(), Color(0xFF0FA38A), Color(0xFF3CD3B0)),
        arac(Icons.forum_rounded, L.t('toplu.baslik'), L.t('toplu.arac'),
            const TopluMesajScreen(), Color(0xFF1FA855), Color(0xFF4CD883)),
        bolum(L.t('saha.ipucu_baslik')),
        Text(L.t('saha.ipucu'), style: TextStyle(color: Renk.soluk, fontSize: 13)),
      ],
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(L.t('tools.araclar')),
          bottom: TabBar(tabs: [
            Tab(icon: const Icon(Icons.show_chart_rounded), text: L.t('piyasa.sekme')),
            Tab(icon: const Icon(Icons.calculate_rounded), text: L.t('hesapla.sekme')),
            Tab(icon: const Icon(Icons.directions_walk_rounded), text: L.t('saha.sekme')),
          ]),
        ),
        // Sekmeler arası yatay kaydırma alttaki sayfa çevirmeyle çakışmasın: yalnızca dokunarak geçilir.
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          children: [const PiyasaSekmesi(), hesapla, saha],
        ),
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
