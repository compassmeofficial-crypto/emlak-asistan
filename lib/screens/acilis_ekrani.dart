import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Uygulama adı henüz kesinleşmedi; tek yerden değişsin diye burada.
const String kUygulamaAdi = 'Emlak Asistan';
const String kSlogan = 'Doğru fiyat. Doğru karar.';

const _zemin1 = Color(0xFF1B2D4A);
const _zemin2 = Color(0xFF070F1E);
const _altinAcik = Color(0xFFFBE9B0);
const _altin = Color(0xFFD8AE55);
const _altinKoyu = Color(0xFFA97B28);

/// Açılışta ~2,4 sn'lik animasyon gösterir, sonra [child]'a yumuşakça geçer.
/// Ekrana dokunmak animasyonu atlar.
class AcilisKapisi extends StatefulWidget {
  const AcilisKapisi({super.key, required this.child, this.sure = const Duration(milliseconds: 2400)});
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

/// 1024x1024'lük tasarım düzleminde çizilen logo; [t] 0..1 animasyon ilerlemesi.
/// t = 1'de tamamlanmış logoyu çizer.
class AcilisLogoPainter extends CustomPainter {
  AcilisLogoPainter(this.t);
  final double t;

  static double _a(double t, double a, double b, [Curve e = Curves.easeOutCubic]) =>
      e.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  static const _altinGrad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [_altinAcik, _altin, Color(0xFFF1CF86), _altinKoyu],
    stops: [0, 0.35, 0.6, 1],
  );
  static const _camGrad = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF9FC6F7), Color(0xFF4F78B8), Color(0xFF26457F)],
    stops: [0, 0.5, 1],
  );
  static const _maviGrad = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF34528A), Color(0xFF14264A)],
  );

  void _kule(Canvas canvas, Rect r, double ilerleme) {
    if (ilerleme <= 0) return;
    final h = r.height * ilerleme;
    final kule = Rect.fromLTWH(r.left, r.bottom - h, r.width, h);
    canvas.drawRect(kule, Paint()..shader = _altinGrad.createShader(r));
    final cam = kule.deflate(math.min(18, r.width * 0.1));
    if (cam.height <= 0) return;
    canvas.save();
    canvas.clipRect(cam);
    canvas.drawRect(cam, Paint()..shader = _camGrad.createShader(Rect.fromLTWH(cam.left, r.top, cam.width, r.height)));
    final cita = Paint()
      ..color = const Color(0xE6E3BC68)
      ..strokeWidth = 2.5;
    for (var y = r.bottom - 52.0; y > kule.top; y -= 52) {
      canvas.drawLine(Offset(cam.left, y), Offset(cam.right, y), cita);
    }
    for (var x = cam.left + 59; x < cam.right; x += 59) {
      canvas.drawLine(Offset(x, cam.top), Offset(x, cam.bottom), cita);
    }
    canvas.restore();
  }

  Path _kismi(Path p, double oran) {
    final m = p.computeMetrics().toList();
    final toplam = m.fold<double>(0, (s, e) => s + e.length);
    var kalan = toplam * oran;
    final out = Path();
    for (final x in m) {
      if (kalan <= 0) break;
      out.addPath(x.extractPath(0, math.min(kalan, x.length)), Offset.zero);
      kalan -= x.length;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1024, size.height / 1024);
    canvas.translate(0, -60);
    // Çizim alanı: logonun kapladığı kutu (~170..870 x 170..880) ortalansın.
    canvas.translate(0, 0);
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 1024, 1024), Paint());

    // Kuleler: soldan sağa gecikmeli yükselir (orta kule en yüksek).
    _kule(canvas, const Rect.fromLTWH(268, 318, 150, 330), _a(t, 0.06, 0.38, Curves.easeOutBack));
    _kule(canvas, const Rect.fromLTWH(606, 318, 150, 330), _a(t, 0.14, 0.46, Curves.easeOutBack));
    _kule(canvas, const Rect.fromLTWH(410, 172, 204, 476), _a(t, 0.00, 0.40, Curves.easeOutBack));

    // Çatı: soldan zirveye, oradan sağa çizilir.
    final cati = Path()
      ..moveTo(180, 742)
      ..lineTo(512, 508)
      ..lineTo(844, 742);
    final catiOran = _a(t, 0.38, 0.62, Curves.easeInOut);
    if (catiOran > 0) {
      final kisim = _kismi(cati, catiOran);
      canvas.drawPath(
          kisim,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 86
            ..strokeJoin = StrokeJoin.miter
            ..shader = const LinearGradient(colors: [Color(0xFFE9C672), Color(0xFF9A6E22)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                .createShader(const Rect.fromLTWH(180, 460, 664, 300)));
      canvas.drawPath(
          kisim,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 54
            ..strokeJoin = StrokeJoin.miter
            ..shader = _maviGrad.createShader(const Rect.fromLTWH(180, 460, 664, 300)));
    }

    // Ok: zikzak çizilir, ucunda ok başı belirir.
    final ok = Path()
      ..moveTo(236, 846)
      ..lineTo(416, 706)
      ..lineTo(508, 782)
      ..lineTo(806, 464);
    final okOran = _a(t, 0.52, 0.86, Curves.easeInOutCubic);
    if (okOran > 0) {
      canvas.drawPath(
          _kismi(ok, okOran),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 58
            ..strokeJoin = StrokeJoin.miter
            ..shader = _altinGrad.createShader(const Rect.fromLTWH(236, 464, 600, 400)));
    }
    final bas = _a(t, 0.82, 0.92, Curves.easeOutBack);
    if (bas > 0) {
      canvas.save();
      canvas.translate(800, 470);
      canvas.scale(bas);
      canvas.translate(-800, -470);
      final basPath = Path()
        ..moveTo(861, 404)
        ..lineTo(842, 524)
        ..lineTo(744, 434)
        ..close();
      canvas.drawPath(basPath, Paint()..shader = _altinGrad.createShader(const Rect.fromLTWH(744, 404, 117, 120)));
      canvas.restore();
    }

    // Parlama: bitişe doğru çapraz bir ışık bandı logonun üstünden geçer.
    final p = _a(t, 0.84, 1.0, Curves.easeInOut);
    if (p > 0 && p < 1) {
      final x = ui.lerpDouble(-200, 1224, p)!;
      final band = Path()
        ..moveTo(x, 0)
        ..lineTo(x + 120, 0)
        ..lineTo(x - 80, 1024)
        ..lineTo(x - 200, 1024)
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
