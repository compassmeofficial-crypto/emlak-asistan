import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Uygulama adı; tek yerden değişsin diye burada.
const String kUygulamaAdi = 'Compass Pro';
const String kSlogan = 'Doğru fiyat. Doğru karar.';

/// Açılışta ~3,4 sn'lik animasyon gösterir, sonra [child]'a yumuşakça geçer.
/// Ekrana dokunmak animasyonu atlar.
class AcilisKapisi extends StatefulWidget {
  const AcilisKapisi({super.key, required this.child, this.sure = const Duration(milliseconds: 3400)});
  final Widget child;
  final Duration sure;

  @override
  State<AcilisKapisi> createState() => _AcilisKapisiState();
}

class _AcilisKapisiState extends State<AcilisKapisi> with SingleTickerProviderStateMixin {
  // preserve: sistemde "animasyonları kaldır" (ya da animasyon ölçeği 0) olsa bile
  // açılış animasyonu normal hızda oynar; marka ekranı kısa ve atlanabilir olduğu için.
  late final AnimationController _c = AnimationController(
      vsync: this, duration: widget.sure, animationBehavior: AnimationBehavior.preserve);
  bool _bitti = false;
  bool _basladi = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _bitir();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_basladi) return;
    _basladi = true;
    _c.forward();
  }

  void _bitir() {
    if (!mounted || _bitti) return;
    setState(() => _bitti = true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _bitti
          ? KeyedSubtree(key: const ValueKey('uygulama'), child: widget.child)
          : GestureDetector(
              key: const ValueKey('acilis'),
              behavior: HitTestBehavior.opaque,
              onTap: _bitir,
              child: AcilisEkrani(animasyon: _c),
            ),
    );
  }
}

/// Açılış ekranı: logo 5 (lacivert zemin, altın pusula + şehir + ev). Emblem ve yazı iki şeffaf
/// katmandır (tool/logo/logo5_hazirla.py üretir); animasyon bu katmanlar üzerinde oynar:
/// altın ışıma açılır, emblem büyüyerek belirir, üzerinden ışık geçer, yazı ortadan açılır.
/// [animasyon] 1'e vardığında tamamlanmış logo görünür.
class AcilisEkrani extends StatelessWidget {
  const AcilisEkrani({super.key, required this.animasyon});
  final Animation<double> animasyon;

  /// Katman görsellerinin en/boy oranı (1044 x 991).
  static const double _oran = 1044 / 991;

  static double _a(double t, double a, double b, [Curve e = Curves.easeOutCubic]) =>
      e.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  /// Çapraz bir ışık bandı [p] (0..1) konumunda çocuğun üstünden geçer; yalnızca çocuğun
  /// opak piksellerine boyar.
  static Widget _parilti(Widget cocuk, double p, {double siddet = 0.55}) {
    if (p <= 0 || p >= 1) return cocuk;
    final c = p * 1.4 - 0.2; // bandın merkezi -0.2..1.2 arasında kayar
    double k(double v) => v.clamp(0.0, 1.0);
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0x00FFFFFF),
          Color.fromRGBO(255, 255, 255, siddet),
          const Color(0x00FFFFFF),
        ],
        stops: [k(c - 0.12), k(c), k(c + 0.12)],
      ).createShader(r),
      child: cocuk,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ekran = MediaQuery.sizeOf(context).width;
    final genislik = math.min(ekran * 0.94, 470.0);
    return Scaffold(
      backgroundColor: const Color(0xFF07244F),
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/logo/zemin.png',
            fit: BoxFit.cover, filterQuality: FilterQuality.high, gaplessPlayback: true),
        SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: animasyon,
              builder: (context, _) {
                final t = animasyon.value;
                final isik = _a(t, 0.0, 0.55, Curves.easeOut);
                final nabiz = 0.5 + 0.5 * math.sin(t * math.pi * 2 * 1.5);
                final ambGiris = _a(t, 0.02, 0.30);
                final ambOlcek = 0.80 + 0.20 * _a(t, 0.02, 0.48, Curves.easeOutBack);
                final yaziAcil = _a(t, 0.52, 0.82);
                final yaziGiris = _a(t, 0.52, 0.70);
                return Semantics(
                  label: kUygulamaAdi,
                  child: SizedBox(
                    key: const ValueKey('acilis-logo'),
                    width: genislik,
                    height: genislik / _oran,
                    child: Stack(fit: StackFit.expand, children: [
                      // Arkadan yükselen altın ışıma (emblemin arkasında).
                      Align(
                        alignment: const Alignment(0, -0.22),
                        child: Opacity(
                          opacity: (isik * (0.55 + 0.25 * nabiz)).clamp(0.0, 1.0),
                          child: Container(
                            width: genislik * (0.55 + 0.35 * isik),
                            height: genislik * (0.55 + 0.35 * isik),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [Color(0x66E9B94E), Color(0x1AE9B94E), Color(0x00E9B94E)],
                                stops: [0, 0.55, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: ambGiris,
                        child: Transform.scale(
                          scale: ambOlcek,
                          alignment: const Alignment(0, -0.2),
                          child: _parilti(
                              Image.asset('assets/logo/amblem.png',
                                  fit: BoxFit.fill, filterQuality: FilterQuality.high, gaplessPlayback: true),
                              _a(t, 0.44, 0.72, Curves.easeInOut)),
                        ),
                      ),
                      if (yaziGiris > 0)
                        Center(
                          child: Opacity(
                          opacity: yaziGiris,
                          child: ClipRect(
                            child: Align(
                              widthFactor: math.max(0.001, yaziAcil),
                              child: SizedBox(
                                width: genislik,
                                height: genislik / _oran,
                                child: _parilti(
                                    Image.asset('assets/logo/yazi.png',
                                        fit: BoxFit.fill,
                                        filterQuality: FilterQuality.high,
                                        gaplessPlayback: true),
                                    _a(t, 0.78, 0.97, Curves.easeInOut),
                                    siddet: 0.45),
                              ),
                            ),
                          ),
                        ),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}
