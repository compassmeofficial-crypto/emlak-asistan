import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../arac_kaydi.dart';
import '../l10n.dart';
import '../profil_resmi.dart';
import '../screens/profile_screen.dart';
import '../theme.dart';

/// Windows (ve diğer masaüstü) sürümü mü? Telefon ve tablette false.
bool get masaustuMu =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

const _altin = Color(0xFFE9B94E);
const _yazi = Color(0xFFC9D4E8);

/// Masaüstü iskeleti: solda lacivert-altın menü, sağda seçili sayfa.
/// Alt menüdeki 5 sekme (Bugün, Ajanda, Portföy, Müşteriler, Araçlar) aynen kullanılır;
/// Harita, Piyasa ve Gelir menüden ayrı sayfa olarak açılır.
class MasaustuKabuk extends StatelessWidget {
  const MasaustuKabuk({super.key, required this.index, required this.onSec, required this.sayfalar});
  final int index;
  final ValueChanged<int> onSec;
  final List<Widget> sayfalar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF06111F),
      body: Row(children: [
        _Menu(index: index, onSec: onSec),
        Expanded(
          child: IndexedStack(
            index: index,
            children: [
              for (var i = 0; i < sayfalar.length; i++)
                KeyedSubtree(key: ValueKey('${L.kod}-m$i'), child: sayfalar[i]),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.index, required this.onSec});
  final int index;
  final ValueChanged<int> onSec;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget baslik(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 12, 6),
          child: Text(t.toUpperCase(),
              style: const TextStyle(fontSize: 11, letterSpacing: 1.6, color: Color(0xFF6F82A3), fontWeight: FontWeight.w700)),
        );
    Widget sekme(int i, String ad, IconData ikon, Color renk, {int? sayi}) =>
        _Oge(ad: ad, ikon: ikon, renk: renk, secili: index == i, sayi: sayi, onTap: () => onSec(i));
    Widget arac(String id, String ad, IconData ikon, Color renk) =>
        _Oge(ad: ad, ikon: ikon, renk: renk, secili: false, onTap: () => aracBul(id)?.ac(context, s));
    return Container(
      width: 248,
      padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF20B1F3A), Color(0xF206111F)],
        ),
        border: Border(right: BorderSide(color: Color(0x26E9B94E))),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.fromLTRB(10, 0, 10, 14), child: _Logo()),
        baslik(L.t('masaustu.calisma_alani')),
        sekme(0, L.t('main.bugun'), Icons.wb_sunny_rounded, const Color(0xFFF2A516)),
        sekme(2, L.t('main.portfoy'), Icons.apartment_rounded, const Color(0xFF2DD4BF),
            sayi: s.mulkler.where((m) => !m.kapandi).length),
        sekme(3, L.t('main.musteriler'), Icons.groups_rounded, const Color(0xFFA78BFA), sayi: s.musteriler.length),
        sekme(1, L.t('main.ajanda'), Icons.event_available_rounded, const Color(0xFF60A5FA)),
        arac('harita', L.t('masaustu.harita'), Icons.place_rounded, const Color(0xFFFB923C)),
        baslik(L.t('masaustu.analiz')),
        arac('piyasa', L.t('piyasa.sekme'), Icons.show_chart_rounded, const Color(0xFF34D399)),
        arac('gelir', L.t('gelir.baslik'), Icons.bar_chart_rounded, const Color(0xFFFACC15)),
        sekme(4, L.t('main.araclar'), Icons.calculate_rounded, const Color(0xFF22D3EE)),
        const Spacer(),
        Material(
          color: Colors.white.withValues(alpha: 0.05),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0x59E9B94E))),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                ProfilResmi(ad: s.ayar['profil_foto'] ?? '', boyut: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.adSoyad.isEmpty ? L.t('ana_kart.profil') : s.adSoyad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    Text(L.t('masaustu.profil_ayarlar'),
                        style: const TextStyle(color: Color(0xFF9FB0CC), fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    Widget altin(Widget w) => ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
          ).createShader(r),
          blendMode: BlendMode.srcIn,
          child: w,
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      altin(const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('COMPASS PRO',
            style: TextStyle(fontFamily: Yazi.serif, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
      )),
      altin(const Text('𝓫𝔂 𝓡𝓪𝓲𝓷𝓪 𝓚𝓪𝓻𝓪', style: TextStyle(fontSize: 15))),
    ]);
  }
}

class _Oge extends StatelessWidget {
  const _Oge({
    required this.ad,
    required this.ikon,
    required this.renk,
    required this.secili,
    required this.onTap,
    this.sayi,
  });
  final String ad;
  final IconData ikon;
  final Color renk;
  final bool secili;
  final VoidCallback onTap;
  final int? sayi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: secili ? const LinearGradient(colors: [_altin, Color(0xFFF6D88A)]) : null,
              boxShadow: secili ? const [BoxShadow(color: Color(0x4DE9B94E), blurRadius: 18, offset: Offset(0, 6))] : null,
            ),
            child: Row(children: [
              Icon(ikon, size: 19, color: secili ? const Color(0xFF0B1F3A) : renk),
              const SizedBox(width: 12),
              Expanded(
                child: Text(ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: secili ? const Color(0xFF0B1F3A) : _yazi,
                        fontWeight: secili ? FontWeight.w800 : FontWeight.w600)),
              ),
              if (sayi != null)
                Text('$sayi',
                    style: TextStyle(fontSize: 12, color: secili ? const Color(0xFF0B1F3A) : _yazi)),
            ]),
          ),
        ),
      ),
    );
  }
}
