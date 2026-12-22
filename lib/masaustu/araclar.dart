import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../arac_kaydi.dart' show mulkSec;
import '../l10n.dart';
import '../matching.dart';
import '../rota.dart';
import '../screens/calculators_ek_screen.dart';
import '../screens/calculators_screen.dart';
import '../screens/kentsel_donusum_screen.dart';
import '../screens/kfe_screen.dart';
import '../screens/valuation_screen.dart';
import '../screens/yatirim_screen.dart';
import 'ortak.dart';

class _Arac {
  const _Arac(this.id, this.ad, this.aciklama, this.ikon, this.renk, {this.panel, this.ac});
  final String id, ad, aciklama;
  final IconData ikon;
  final Color renk;

  /// Sağ panelde açılan hesaplayıcı.
  final Widget Function()? panel;

  /// Ayrı ekranda açılan araç.
  final Future<void> Function(BuildContext context, AppState s)? ac;
}

List<_Arac> _araclar() => [
  _Arac(
    'kredi',
    L.t('tools.kredi_ve_taksit'),
    L.t('tools.konut_kredisi_aylik_taksit_toplam'),
    Icons.account_balance_rounded,
    const Color(0xFF2F7BEA),
    panel: () => const KrediTab(),
  ),
  _Arac(
    'tapu',
    L.t('tools.tapu_harci_ve_masraf'),
    L.t('tools.alici_ve_satici_icin_harc'),
    Icons.receipt_long_rounded,
    const Color(0xFFF2A516),
    panel: () => const TapuTab(),
  ),
  _Arac(
    'komisyon',
    L.t('tools.komisyon'),
    L.t('tools.satis_veya_kira_komisyonu_ve'),
    Icons.handshake_rounded,
    const Color(0xFFE0457B),
    panel: () => const KomisyonTab(),
  ),
  _Arac(
    'getiri',
    L.t('calculators.kira_getirisi'),
    L.t('masaustu.arac_getiri'),
    Icons.savings_rounded,
    const Color(0xFF0FA38A),
    panel: () => const GetiriTab(),
  ),
  _Arac(
    'kapora',
    L.t('calculators.kapora'),
    L.t('masaustu.arac_kapora'),
    Icons.request_quote_rounded,
    const Color(0xFF8E5CE0),
    panel: () => const KaporaTab(),
  ),
  _Arac(
    'alan',
    L.t('calculators.alan_cevirici'),
    L.t('tools.donum_hektar_m2_net_brut'),
    Icons.square_foot_rounded,
    const Color(0xFF14A7C9),
    panel: () => const AlanTab(),
  ),
  _Arac(
    'birim',
    L.t('calculators.birim_fiyat'),
    L.t('masaustu.arac_birim'),
    Icons.price_change_rounded,
    const Color(0xFF16A34A),
    panel: () => const BirimFiyatTab(),
  ),
  _Arac(
    'kira_artisi',
    L.t('calculators.kira_artisi'),
    L.t('piyasa.kira_arac'),
    Icons.trending_up_rounded,
    const Color(0xFFE8604C),
    panel: () => const KiraArtisTab(),
  ),
  _Arac(
    'donusum',
    L.t('donusum.baslik'),
    L.t('donusum.aciklama'),
    Icons.location_city_rounded,
    const Color(0xFF7C3AED),
    ac: (c, s) => masaustuAc(c, const KentselDonusumScreen()),
  ),
  _Arac(
    'degerleme',
    L.t('tools.hizli_degerleme'),
    L.t('tools.emsallerden_fiyat_araligi_guven_pu'),
    Icons.analytics_rounded,
    const Color(0xFFD4A017),
    ac: (c, s) => masaustuAc(c, const ValuationScreen()),
  ),
  _Arac(
    'yatirim',
    L.t('masaustu.yatirim_sunumu'),
    L.t('masaustu.belge_yatirim'),
    Icons.stacked_bar_chart_rounded,
    const Color(0xFFB45309),
    ac: (c, s) async {
      final m = await mulkSec(c, s);
      if (m != null && c.mounted) await masaustuAc(c, YatirimScreen(mulk: m));
    },
  ),
  _Arac(
    'kfe',
    L.t('tools.konut_fiyat_trendi'),
    L.t('masaustu.arac_kfe'),
    Icons.stacked_line_chart_rounded,
    const Color(0xFFBE123C),
    ac: (c, s) => masaustuAc(c, const KfeScreen()),
  ),
  _Arac(
    'rota',
    L.t('rota.baslik'),
    L.t('rota.arac'),
    Icons.route_rounded,
    const Color(0xFF3B82F6),
    ac: (c, s) => Rota.goster(c, s, DateTime.now()),
  ),
];

/// Masaüstü araçlar: solda araç ızgarası, sağda seçili hesaplayıcı.
class MAraclar extends StatefulWidget {
  const MAraclar({super.key});
  @override
  State<MAraclar> createState() => _MAraclarState();
}

class _MAraclarState extends State<MAraclar> {
  String _secili = 'kredi';
  final _ara = TextEditingController();

  @override
  void dispose() {
    _ara.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final hepsi = _araclar();
    final q = _ara.text.trim();
    final liste = q.isEmpty ? hepsi : hepsi.where((a) => trContains('${a.ad} ${a.aciklama}', q)).toList();
    final secili = hepsi.firstWhere((a) => a.id == _secili, orElse: () => hepsi.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(
          L.t('main.araclar'),
          alt: L.t('masaustu.araclar_alt'),
          sag: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _ara,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: girisSusu(
                  ipucu: L.t('masaustu.arac_ara'),
                  onSimge: const Icon(Icons.search_rounded, color: MR.soluk, size: 19),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 12,
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PanelBaslik(
                        L.t('masaustu.hesap_araclari'),
                        sag: SolukYazi(L.t('masaustu.n_arac', {'n': hepsi.length})),
                      ),
                      Expanded(
                        child: GridView.builder(
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 300,
                            mainAxisExtent: 124,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: liste.length,
                          itemBuilder: (context, i) {
                            final a = liste[i];
                            final sec = a.id == secili.id && a.panel != null;
                            return Material(
                              color: sec ? const Color(0xFF1A3157) : Colors.white.withValues(alpha: 0.04),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: sec ? MR.altin : const Color(0x14FFFFFF)),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  if (a.panel != null) {
                                    setState(() => _secili = a.id);
                                  } else {
                                    a.ac!(context, s);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(10),
                                              gradient: LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [Color.lerp(a.renk, Colors.white, 0.25)!, a.renk],
                                              ),
                                            ),
                                            child: Icon(a.ikon, color: Colors.white, size: 20),
                                          ),
                                          const Spacer(),
                                          if (a.panel == null)
                                            const Icon(Icons.open_in_new_rounded, color: MR.etiket, size: 16),
                                        ],
                                      ),
                                      const Spacer(),
                                      Text(
                                        a.ad,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      SolukYazi(a.aciklama, boyut: 12),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 9,
                child: Panel(
                  vurgu: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PanelBaslik(secili.ad, altBosluk: 2),
                      SolukYazi(secili.aciklama, boyut: 12.5),
                      const SizedBox(height: 8),
                      const Divider(color: MR.cizgi, height: 1),
                      Expanded(child: KeyedSubtree(key: ValueKey(secili.id), child: secili.panel!())),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
