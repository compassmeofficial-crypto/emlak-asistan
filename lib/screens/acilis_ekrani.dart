import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Uygulama adı henüz kesinleşmedi; tek yerden değişsin diye burada.
const String kUygulamaAdi = 'Compass Pro';
const String kSlogan = 'Doğru fiyat. Doğru karar.';

const _zemin1 = Color(0xFF1B2D4A);
const _zemin2 = Color(0xFF070F1E);
const _altin = Color(0xFFD8AE55);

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

class AcilisEkrani extends StatelessWidget {
  const AcilisEkrani({super.key, required this.animasyon});
  final Animation<double> animasyon;

  static double _aralik(double t, double a, double b, [Curve e = Curves.easeOutCubic]) =>
      e.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _zemin2,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.25),
            radius: 1.0,
            colors: [_zemin1, Color(0xFF0E1B31), _zemin2],
            stops: [0, 0.55, 1],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: animasyon,
              builder: (context, _) {
                final t = animasyon.value;
                final ad = _aralik(t, 0.55, 0.80);
                final slogan = _aralik(t, 0.72, 0.95);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 320,
                      height: 320,
                      child: CustomPaint(painter: AcilisLogoPainter(t)),
                    ),
                    const SizedBox(height: 18),
                    Opacity(
                      opacity: ad,
                      child: Transform.translate(
                        offset: Offset(0, 10 * (1 - ad)),
                        child: const Text(
                          kUygulamaAdi,
                          style: TextStyle(
                            color: Colors.white,
                            fontFamily: Yazi.serif,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: slogan,
                      child: Text(
                        kSlogan.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _altin,
                          fontFamily: Yazi.sans,
                          fontSize: 12.5,
                          letterSpacing: 2.2 + 1.6 * (1 - slogan),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 512x512'lik tasarım düzleminde çizilen pusula-ev logosu; [t] 0..1 animasyon ilerlemesi.
/// Sıra: halkalar çizilir, pusula uçları dışarı uzar, ev yerine oturur, son olarak ışık geçer.
/// t = 1'de tamamlanmış logoyu çizer.
class AcilisLogoPainter extends CustomPainter {
  AcilisLogoPainter(this.t);
  final double t;

  static const _krem = Color(0xFFF3EEDD);
  static const _lacivert = Color(0xFF0B1F3A);
  static const _altin1 = Color(0xFFF6D27A);
  static const _altin2 = Color(0xFFE3B04B);
  static const _altin3 = Color(0xFFB98A2E);

  static double _a(double t, double a, double b, [Curve e = Curves.easeOutCubic]) =>
      e.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  void _uc(Canvas canvas, double derece, double uzama) {
    if (uzama <= 0) return;
    canvas.save();
    canvas.translate(256, 256);
    canvas.rotate(derece * math.pi / 180);
    final tepe = Offset(0, -228 * uzama);
    final acik = Path()
      ..moveTo(tepe.dx, tepe.dy)
      ..lineTo(-30, -18)
      ..lineTo(0, 6)
      ..close();
    final koyu = Path()
      ..moveTo(tepe.dx, tepe.dy)
      ..lineTo(30, -18)
      ..lineTo(0, 6)
      ..close();
    canvas.drawPath(
        acik,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_altin1, _altin2])
              .createShader(const Rect.fromLTWH(-30, -228, 60, 240)));
    canvas.drawPath(koyu, Paint()..color = _altin3);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 512, size.height / 512);
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 512, 512), Paint());

    // Halkalar: tepeden başlayıp saat yönünde çizilir.
    final dis = _a(t, 0.00, 0.40, Curves.easeInOut);
    if (dis > 0) {
      canvas.drawArc(
          Rect.fromCircle(center: const Offset(256, 256), radius: 176),
          -math.pi / 2,
          2 * math.pi * dis,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 24
            ..strokeCap = StrokeCap.butt
            ..color = _krem);
    }
    final ic = _a(t, 0.10, 0.46, Curves.easeInOut);
    if (ic > 0) {
      canvas.drawArc(
          Rect.fromCircle(center: const Offset(256, 256), radius: 146),
          -math.pi / 2,
          2 * math.pi * ic,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..color = _altin2);
    }

    // Pusula uçları: merkezden dışarı uzar (hafif yaylanma).
    final uzama = _a(t, 0.26, 0.64, Curves.easeOutBack);
    for (final d in [0.0, 90.0, 180.0, 270.0]) {
      _uc(canvas, d, uzama);
    }

    // Ev: yerine oturur.
    final ev = _a(t, 0.46, 0.76, Curves.easeOutBack);
    if (ev > 0) {
      canvas.save();
      canvas.translate(256, 256);
      canvas.scale(ev);
      canvas.translate(-256, -256);
      final govde = Path()
        ..moveTo(256, 158)
        ..lineTo(354, 246)
        ..lineTo(330, 246)
        ..lineTo(330, 338)
        ..lineTo(182, 338)
        ..lineTo(182, 246)
        ..lineTo(158, 246)
        ..close();
      final cizgi = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeJoin = StrokeJoin.round
        ..color = _lacivert;
      canvas.drawPath(govde, cizgi);
      const baca = Rect.fromLTWH(298, 170, 24, 46);
      canvas.drawRect(baca, Paint()..style = PaintingStyle.stroke..strokeWidth = 10..color = _lacivert);
      canvas.drawPath(govde, Paint()..color = _krem);
      canvas.drawRect(baca, Paint()..color = _krem);
      canvas.drawPath(
          Path()
            ..moveTo(204, 254)
            ..lineTo(256, 208)
            ..lineTo(308, 254),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = _altin2);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(238, 282, 36, 56), const Radius.circular(3)),
          Paint()..color = _lacivert);
      canvas.restore();
    }

    // Parlama: bitişe doğru çapraz bir ışık bandı logonun üstünden geçer.
    final p = _a(t, 0.84, 1.0, Curves.easeInOut);
    if (p > 0 && p < 1) {
      final x = ui.lerpDouble(-100, 612, p)!;
      final band = Path()
        ..moveTo(x, 0)
        ..lineTo(x + 60, 0)
        ..lineTo(x - 40, 512)
        ..lineTo(x - 100, 512)
        ..close();
      canvas.drawPath(
          band,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..color = const Color(0x66FFFFFF));
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(AcilisLogoPainter old) => old.t != t;
}
