import 'package:flutter/material.dart';

import 'arama_screen.dart';

import '../l10n.dart';
import '../tema_modu.dart';
import '../theme.dart';
import 'dil_menusu.dart';

/// Ana ekranın üstündeki iki düğme: görünüm (aydınlık/karanlık) ve dil.
class UstDugmeler extends StatelessWidget {
  const UstDugmeler({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TemaModu.ornek,
      builder: (context, _) => Row(
        children: [
          const Expanded(child: MarkaYazisi()),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: L.t('arama.buton'),
            child: Material(
              color: Renk.lacivertAcik,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AramaScreen())),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Icon(Icons.search_rounded, size: 20, color: Renk.lacivert),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          const TemaDugmesi(),
          const SizedBox(width: 8),
          const DilDugmesi(),
        ],
      ),
    );
  }
}

/// Üst sol köşedeki altın "COMPASS PRO by Raina Kara" yazısı; üzerinden ışık geçer.
/// "Animasyonları azalt" açıksa durağandır.
class MarkaYazisi extends StatefulWidget {
  const MarkaYazisi({super.key});

  @override
  State<MarkaYazisi> createState() => _MarkaYazisiState();
}

class _MarkaYazisiState extends State<MarkaYazisi> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  /// Açılış animasyonundaki "by Raina Kara" imzasının altını ve parıltısı.
  static Widget _altin(String metin, TextStyle stil, double isik) {
    final tp = TextPainter(text: TextSpan(text: metin, style: stil), textDirection: TextDirection.ltr)
      ..layout();
    final rect = Rect.fromLTWH(0, 0, tp.width, tp.height);
    double k(double v) => v.clamp(0.0, 1.0);
    return Stack(children: [
      Text(metin,
          style: stil.copyWith(
            foreground: Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
                stops: [0, 0.4, 0.75, 1],
              ).createShader(rect),
            shadows: const [
              Shadow(color: Color(0xA6E9B94E), blurRadius: 10),
              Shadow(color: Color(0x66FFD98A), blurRadius: 22),
            ],
          )),
      if (isik > 0 && isik < 1)
        Text(metin,
            style: stil.copyWith(
              foreground: Paint()
                ..shader = LinearGradient(
                  colors: const [Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF)],
                  stops: [k(isik - 0.12), k(isik), k(isik + 0.12)],
                ).createShader(rect),
            )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    const ust = TextStyle(
        fontFamily: Yazi.serif, fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: 2, height: 1.1);
    const alt = TextStyle(fontSize: 14, height: 1.2);
    return Semantics(
      label: 'Compass Pro by Raina Kara',
      excludeSemantics: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedBuilder(
            animation: _a,
            builder: (context, _) {
              // Işık bandı soldan sağa geçer, sonra kısa bir süre dinlenir.
              final isik = _a.value * 1.6 - 0.2;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _altin('COMPASS PRO', ust, isik),
                  _altin('𝓫𝔂 𝓡𝓪𝓲𝓷𝓪 𝓚𝓪𝓻𝓪', alt, isik - 0.1),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

IconData temaSimgesi(TemaSecimi s) => switch (s) {
      TemaSecimi.sistem => Icons.brightness_auto_rounded,
      TemaSecimi.aydinlik => Icons.light_mode_rounded,
      TemaSecimi.karanlik => Icons.dark_mode_rounded,
    };

String temaAdi(TemaSecimi s) => switch (s) {
      TemaSecimi.sistem => L.t('tema.sistem'),
      TemaSecimi.aydinlik => L.t('tema.aydinlik'),
      TemaSecimi.karanlik => L.t('tema.karanlik'),
    };

/// Seçili görünümü gösteren yuvarlak düğme; dokununca seçim ekranını açar.
class TemaDugmesi extends StatelessWidget {
  const TemaDugmesi({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: L.t('tema.baslik'),
      child: Material(
        color: Renk.lacivertAcik,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => temaSec(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Icon(temaSimgesi(TemaModu.secim), size: 20, color: Renk.lacivert),
          ),
        ),
      ),
    );
  }
}

/// Görünüm seçim ekranı: üç kart, her birinde küçük bir önizleme.
Future<void> temaSec(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Renk.zemin,
    builder: (ctx) => const _TemaSecimi(),
  );
}

class _TemaSecimi extends StatelessWidget {
  const _TemaSecimi();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TemaModu.ornek,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Row(children: [
                  Icon(Icons.contrast_rounded, color: Renk.lacivert),
                  const SizedBox(width: 10),
                  Text(L.t('tema.baslik'),
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800, color: Renk.lacivert)),
                ]),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final s in TemaSecimi.values) ...[
                    Expanded(child: _TemaKarti(secim: s)),
                    if (s != TemaSecimi.values.last) const SizedBox(width: 10),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TemaKarti extends StatelessWidget {
  const _TemaKarti({required this.secim});
  final TemaSecimi secim;

  @override
  Widget build(BuildContext context) {
    final secili = TemaModu.secim == secim;
    return Semantics(
      button: true,
      selected: secili,
      label: temaAdi(secim),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => TemaModu.sec(secim),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: BoxDecoration(
            color: secili ? Renk.lacivertAcik : Renk.yuzey,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: secili ? Renk.lacivert : Renk.cizgi, width: secili ? 1.8 : 1),
          ),
          child: Column(
            children: [
              _Onizleme(secim: secim),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(temaSimgesi(secim), size: 16, color: Renk.lacivert),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(temaAdi(secim),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Renk.lacivert)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Icon(secili ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 20, color: secili ? Renk.lacivert : Renk.soluk),
            ],
          ),
        ),
      ),
    );
  }
}

/// Telefon ekranını andıran küçük önizleme. "Sistem" için yarısı aydınlık, yarısı karanlık.
class _Onizleme extends StatelessWidget {
  const _Onizleme({required this.secim});
  final TemaSecimi secim;

  static const _acik = (
    zemin: Color(0xFFF6F8FB),
    kart: Color(0xFFFFFFFF),
    cizgi: Color(0xFFE2E8F0),
    ana: Color(0xFF0B1F3A),
  );
  static const _koyu = (
    zemin: Color(0xFF0B1220),
    kart: Color(0xFF152033),
    cizgi: Color(0xFF2A3850),
    ana: Color(0xFFE8EEF7),
  );

  Widget _yarim(({Color zemin, Color kart, Color cizgi, Color ana}) p) {
    return Container(
      color: p.zemin,
      padding: const EdgeInsets.all(7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 28, height: 5, decoration: BoxDecoration(color: p.ana, borderRadius: BorderRadius.circular(3))),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: p.kart,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.cizgi),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Container(width: 18, height: 4, decoration: BoxDecoration(color: const Color(0xFFE5384F), borderRadius: BorderRadius.circular(2))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final icerik = switch (secim) {
      TemaSecimi.aydinlik => _yarim(_acik),
      TemaSecimi.karanlik => _yarim(_koyu),
      TemaSecimi.sistem => Stack(children: [
          Positioned.fill(child: _yarim(_koyu)),
          Positioned.fill(child: ClipRect(clipper: _SolYari(), child: _yarim(_acik))),
        ]),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(height: 74, width: double.infinity, child: icerik),
    );
  }
}

class _SolYari extends CustomClipper<Rect> {
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width / 2, size.height);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}
