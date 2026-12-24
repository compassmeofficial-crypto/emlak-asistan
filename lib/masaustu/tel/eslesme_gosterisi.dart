import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Eşleşme gösterisi: telefon ve bilgisayar arasında akan ışık + radar halkaları ("Taranıyor…"),
/// eşleşince altın onay işareti patlaması ve "Merhaba, Ad Soyad!". Telefonda ve bilgisayarda aynı.
class EslesmeGosterisi extends StatefulWidget {
  const EslesmeGosterisi({super.key, required this.tamam, required this.baslik, this.alt, this.boyut = 220});

  /// false: taranıyor (sürekli döner); true: eşleşme tamamlandı (bir kez oynar).
  final bool tamam;
  final String baslik;
  final String? alt;
  final double boyut;

  static const lacivert = Color(0xFF0B1E3F);
  static const altin = Color(0xFFE9B94E);
  static const altinAcik = Color(0xFFF6D98B);

  @override
  State<EslesmeGosterisi> createState() => _EslesmeGosterisiState();
}

class _EslesmeGosterisiState extends State<EslesmeGosterisi> with TickerProviderStateMixin {
  late final _tarama = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final _bitis = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  @override
  void didUpdateWidget(EslesmeGosterisi eski) {
    super.didUpdateWidget(eski);
    if (eski.tamam != widget.tamam) _baslat();
  }

  void _baslat() {
    final sakin = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (widget.tamam) {
      _tarama.stop();
      sakin ? _bitis.value = 1 : _bitis.forward(from: 0);
    } else {
      _bitis.value = 0;
      sakin ? _tarama.value = 0.5 : _tarama.repeat();
    }
  }

  @override
  void dispose() {
    _tarama.dispose();
    _bitis.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.boyut;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: b * 1.5,
          height: b,
          child: AnimatedBuilder(
            animation: Listenable.merge([_tarama, _bitis]),
            builder: (_, _) => CustomPaint(
              painter: _Cizim(tarama: _tarama.value, bitis: _bitis.value, tamam: widget.tamam),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(alignment: Alignment.centerLeft, child: _cihaz(Icons.smartphone_rounded, b)),
                  Align(alignment: Alignment.centerRight, child: _cihaz(Icons.desktop_windows_rounded, b)),
                  if (widget.tamam)
                    Transform.scale(
                      scale: Curves.elasticOut.transform(((_bitis.value - 0.1) / 0.6).clamp(0.0, 1.0)),
                      child: Container(
                        width: b * 0.38,
                        height: b * 0.38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [EslesmeGosterisi.altinAcik, EslesmeGosterisi.altin],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [BoxShadow(color: EslesmeGosterisi.altin.withValues(alpha: 0.6), blurRadius: 28)],
                        ),
                        child: Icon(Icons.check_rounded, color: EslesmeGosterisi.lacivert, size: b * 0.26),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: c),
          ),
          child: Column(
            key: ValueKey('${widget.tamam}${widget.baslik}'),
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.baslik,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: widget.tamam ? 22 : 18,
                  fontWeight: FontWeight.w800,
                  color: widget.tamam ? EslesmeGosterisi.altin : null,
                ),
              ),
              if (widget.alt != null) ...[
                const SizedBox(height: 6),
                Text(widget.alt!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.35)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _cihaz(IconData ikon, double b) => Container(
    width: b * 0.34,
    height: b * 0.34,
    decoration: BoxDecoration(
      color: EslesmeGosterisi.lacivert,
      borderRadius: BorderRadius.circular(b * 0.09),
      border: Border.all(color: EslesmeGosterisi.altin.withValues(alpha: 0.8), width: 1.6),
      boxShadow: [BoxShadow(color: EslesmeGosterisi.altin.withValues(alpha: widget.tamam ? 0.45 : 0.18), blurRadius: 18)],
    ),
    child: Icon(ikon, color: EslesmeGosterisi.altinAcik, size: b * 0.18),
  );
}

class _Cizim extends CustomPainter {
  _Cizim({required this.tarama, required this.bitis, required this.tamam});
  final double tarama, bitis;
  final bool tamam;

  @override
  void paint(Canvas c, Size s) {
    final orta = Offset(s.width / 2, s.height / 2);
    final kenar = s.height * 0.17;
    final sol = Offset(kenar, orta.dy), sag = Offset(s.width - kenar, orta.dy);
    final altin = EslesmeGosterisi.altin;

    // Cihazlar arasındaki noktalı hat.
    final hat = Paint()
      ..color = altin.withValues(alpha: tamam ? 0.9 : 0.35)
      ..strokeWidth = tamam ? 3 : 2
      ..strokeCap = StrokeCap.round;
    final bas = sol.dx + kenar + 6, son = sag.dx - kenar - 6;
    if (tamam) {
      final dolu = (bitis / 0.25).clamp(0.0, 1.0);
      c.drawLine(Offset(bas, orta.dy), Offset(bas + (son - bas) * dolu, orta.dy), hat);
    } else {
      for (var x = bas; x < son; x += 10) {
        c.drawLine(Offset(x, orta.dy), Offset(math.min(x + 4, son), orta.dy), hat);
      }
      // İki yöne akan ışık topları.
      for (final (t, yon) in [(tarama, 1.0), ((tarama + 0.5) % 1, -1.0)]) {
        final x = yon > 0 ? bas + (son - bas) * t : son - (son - bas) * t;
        final p = Paint()
          ..color = EslesmeGosterisi.altinAcik
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        c.drawCircle(Offset(x, orta.dy), 5, p);
      }
    }

    // Radar halkaları (taranırken) ya da patlama halkaları (eşleşince).
    final halka = Paint()..style = PaintingStyle.stroke;
    if (!tamam) {
      for (var i = 0; i < 3; i++) {
        final t = (tarama + i / 3) % 1;
        halka
          ..strokeWidth = 2
          ..color = altin.withValues(alpha: (1 - t) * 0.5);
        c.drawCircle(orta, s.height * (0.1 + 0.38 * t), halka);
      }
    } else {
      for (var i = 0; i < 2; i++) {
        final t = ((bitis - 0.15 - i * 0.12) / 0.6).clamp(0.0, 1.0);
        if (t <= 0 || t >= 1) continue;
        halka
          ..strokeWidth = 3 * (1 - t)
          ..color = altin.withValues(alpha: (1 - t) * 0.8);
        c.drawCircle(orta, s.height * (0.2 + 0.45 * t), halka);
      }
      // Kıvılcımlar.
      final k = ((bitis - 0.2) / 0.7).clamp(0.0, 1.0);
      if (k > 0 && k < 1) {
        final p = Paint()..color = EslesmeGosterisi.altinAcik.withValues(alpha: 1 - k);
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          final r = s.height * (0.22 + 0.3 * Curves.easeOut.transform(k));
          c.drawCircle(orta + Offset(math.cos(a), math.sin(a)) * r, 3 * (1 - k) + 1, p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Cizim e) => e.tarama != tarama || e.bitis != bitis || e.tamam != tamam;
}
