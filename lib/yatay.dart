import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Yan tutulan telefon: ekran geniş ama alçaktır. Tabletler (kısa kenarı 600'den büyük) buna girmez.
bool yatayTelefon(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.width > s.height && s.height < 600;
}

/// Yan tutulan telefonda bütün arayüzü [yatayOlcek] oranında küçültür; dik ekranda hiçbir şeyi değiştirmez.
/// Çevrilince açık sayfa kaybolmasın diye iki durumda da aynı ağaç kurulur.
const yatayOlcek = 0.8;

Widget? yatayCerceve(BuildContext context, Widget? child) {
  if (child == null) return null;
  final mq = MediaQuery.of(context);
  final o = mq.size.width > mq.size.height && mq.size.height < 480 ? yatayOlcek : 1.0;
  final boy = mq.size / o;
  return FittedBox(
    fit: BoxFit.fill,
    child: SizedBox.fromSize(
      size: boy,
      child: MediaQuery(
        data: mq.copyWith(
          size: boy,
          devicePixelRatio: mq.devicePixelRatio * o,
          padding: mq.padding / o,
          viewPadding: mq.viewPadding / o,
          viewInsets: mq.viewInsets / o,
          systemGestureInsets: mq.systemGestureInsets / o,
        ),
        child: DonusSoleni(child: child),
      ),
    ),
  );
}

bool _hareketsiz(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Telefon çevrilince [child] eski yerinden yeni yerine süzülerek yerleşir. [ad] iki düzende de aynı parçayı
/// gösterir; [sira] büyüdükçe daha geç kalkar.
class YerineKay extends StatefulWidget {
  const YerineKay({super.key, required this.ad, this.sira = 0, required this.child});
  final String ad;
  final int sira;
  final Widget child;

  @override
  State<YerineKay> createState() => _YerineKayState();
}

class _YerineKayState extends State<YerineKay> with SingleTickerProviderStateMixin {
  /// Parçanın son yeri: ortası (ekrana oranla), genişliği (piksel) ve ekranın yönü.
  static final _son = <String, (Offset, double, bool)>{};
  static const _ucus = 780, _aralik = 65;

  AnimationController? _c;
  bool? _yatay;
  bool _gizli = false;
  Offset _fark = Offset.zero;
  double _olcek = 1, _egik = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final y = yatayTelefon(context);
    if (y != _yatay) {
      final e = _son[widget.ad];
      _yatay = y;
      // Arkada kalan sayfa sessizce yerleşir.
      if (e != null && e.$3 != y && !_hareketsiz(context) && TickerMode.valuesOf(context).enabled) {
        _gizli = true; // ilk karede yeni yeri ölçülür
        WidgetsBinding.instance.addPostFrameCallback((_) => _kalk(e.$1, e.$2));
        return;
      }
    }
    _yazVeBekle();
  }

  @override
  void didUpdateWidget(YerineKay eski) {
    super.didUpdateWidget(eski);
    _yazVeBekle();
  }

  void _yazVeBekle() => WidgetsBinding.instance.addPostFrameCallback((_) => _olc());

  /// Bulunduğu yer kaydedilir: (ortası, kutusu, ekranın boyu).
  (Offset, Size, Size)? _olc() {
    if (!mounted) return null;
    final k = context.findRenderObject(), u = Overlay.maybeOf(context)?.context.findRenderObject();
    if (k is! RenderBox || !k.hasSize || u is! RenderBox || !u.hasSize || u.size.isEmpty) return null;
    final o = k.localToGlobal(k.size.center(Offset.zero), ancestor: u);
    _son[widget.ad] = (Offset(o.dx / u.size.width, o.dy / u.size.height), k.size.width, _yatay ?? false);
    return (o, k.size, u.size);
  }

  void _kalk(Offset oran, double en) {
    final m = _olc();
    if (!mounted) return;
    if (m == null || m.$2.width == 0) {
      setState(() => _gizli = false);
      return;
    }
    final (orta, kutu, ekran) = m;
    final fark = Offset(oran.dx * ekran.width, oran.dy * ekran.height) - orta;
    final sure = _ucus + widget.sira * _aralik;
    _c?.dispose();
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: sure))..forward();
    setState(() {
      _gizli = false;
      _fark = Offset(fark.dx.clamp(-ekran.width, ekran.width), fark.dy.clamp(-ekran.height, ekran.height));
      _olcek = (en / kutu.width).clamp(0.55, 1.5);
      _egik = widget.sira.isEven ? 0.16 : -0.16;
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return AnimatedBuilder(
      animation: c ?? kAlwaysCompleteAnimation,
      child: widget.child,
      builder: (_, child) {
        final bas = widget.sira * _aralik / (_ucus + widget.sira * _aralik);
        final v = c == null ? 1.0 : ((c.value - bas) / (1 - bas)).clamp(0.0, 1.0);
        // Varınca hafifçe geçip yerine oturur.
        final t = Curves.easeOutBack.transform(v), kalan = 1 - t, yay = math.sin(v * math.pi);
        return Opacity(
          opacity: _gizli ? 0 : 1,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0009)
              ..translateByDouble(_fark.dx * kalan + _fark.dy.sign * 34 * yay, _fark.dy * kalan - 26 * yay, 0, 1)
              ..rotateY(v == 1 ? 0 : _egik * 2.4 * yay)
              ..rotateZ(v == 1 ? 0 : _egik * kalan)
              ..scaleByDouble(1 + (_olcek - 1) * kalan, 1 + (_olcek - 1) * kalan, 1, 1),
            child: child,
          ),
        );
      },
    );
  }
}

/// Telefon çevrilince ekranın üstünden altın bir ışık geçer, kıvılcımlar saçılır, ortada pusula döner.
class DonusSoleni extends StatefulWidget {
  const DonusSoleni({super.key, required this.child});
  final Widget child;

  @override
  State<DonusSoleni> createState() => _DonusSoleniState();
}

class _DonusSoleniState extends State<DonusSoleni> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150), value: 1);
  bool? _yatay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final y = yatayTelefon(context);
    if (_yatay != null && y != _yatay && !_hareketsiz(context)) _c.forward(from: 0);
    _yatay = y;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) =>
                _c.value == 1 ? const SizedBox() : CustomPaint(painter: SolenCizer(_c.value, _yatay ?? false)),
          ),
        ),
      ]);
}

class SolenCizer extends CustomPainter {
  const SolenCizer(this.t, this.yatay);
  final double t;
  final bool yatay;
  static const _altin = Color(0xFFE9B94E), _acik = Color(0xFFFFF1C4), _mavi = Color(0xFF7DB7FF);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, orta = size.center(Offset.zero);
    // Işık bandı: köşeden köşeye
    final g = Curves.easeInOutCubic.transform((t / 0.72).clamp(0.0, 1.0)), sonme = math.sin((t / 0.8).clamp(0.0, 1.0) * math.pi);
    final boy = w + h, x = -h * 0.6 + (boy + h * 0.6) * g;
    canvas.save();
    canvas.skew(-0.45, 0);
    canvas.drawRect(
        Rect.fromLTWH(x - 130 + h * 0.2, -20, 260, h + 40),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(colors: [
            _altin.withValues(alpha: 0),
            _altin.withValues(alpha: 0.34 * sonme),
            _acik.withValues(alpha: 0.62 * sonme),
            _altin.withValues(alpha: 0.34 * sonme),
            _altin.withValues(alpha: 0),
          ]).createShader(Rect.fromLTWH(x - 130 + h * 0.2, 0, 260, h)));
    canvas.restore();

    // Kıvılcımlar: bant geçerken doğar, savrulup söner
    final r = math.Random(7);
    for (var i = 0; i < 90; i++) {
      final px = r.nextDouble() * w, py = r.nextDouble() * h, hiz = 30 + r.nextDouble() * 90, aci = r.nextDouble() * math.pi * 2;
      final boyu = 1.2 + r.nextDouble() * 3.4, renk = r.nextInt(5) == 0 ? _mavi : r.nextInt(3) == 0 ? _acik : _altin;
      final dogus = 0.08 + 0.55 * ((px + py * 0.45) / (w + h * 0.45));
      final v = (t - dogus) / 0.36;
      if (v <= 0 || v >= 1) continue;
      final o = Offset(px + math.cos(aci) * hiz * v, py + math.sin(aci) * hiz * v + 40 * v * v);
      final a = math.sin(v * math.pi), b = boyu * (0.6 + a);
      final p = Paint()..color = renk.withValues(alpha: a);
      canvas.drawPath(
          Path()
            ..moveTo(o.dx, o.dy - b * 2)
            ..quadraticBezierTo(o.dx, o.dy, o.dx + b * 2, o.dy)
            ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + b * 2)
            ..quadraticBezierTo(o.dx, o.dy, o.dx - b * 2, o.dy)
            ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - b * 2),
          p);
    }

    // Pusula: telefonla birlikte çeyrek tur döner
    final k = (t / 0.85).clamp(0.0, 1.0), gor = math.sin(k * math.pi);
    if (gor <= 0) return;
    final cap = math.min(w, h) * (0.17 + 0.05 * k), donus = (yatay ? -1 : 1) * (1 - Curves.easeOutBack.transform(k)) * math.pi / 2;
    final halka = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = _altin.withValues(alpha: 0.9 * gor);
    canvas.save();
    canvas.translate(orta.dx, orta.dy);
    canvas.drawCircle(Offset.zero, cap * 1.16, Paint()..color = const Color(0xFF0B1F3A).withValues(alpha: 0.42 * gor));
    canvas.rotate(donus);
    canvas.drawCircle(Offset.zero, cap, halka);
    for (var i = 0; i < 24; i++) {
      canvas.drawLine(Offset(0, -cap * (i % 6 == 0 ? 0.80 : 0.9)), Offset(0, -cap * 0.97), halka..strokeWidth = i % 6 == 0 ? 3 : 1.4);
      canvas.rotate(math.pi / 12);
    }
    for (final (yon, renk) in [(0.0, _acik), (math.pi, const Color(0xFF9DB0CC))]) {
      canvas.save();
      canvas.rotate(yon);
      canvas.drawPath(
          Path()
            ..moveTo(0, -cap * 0.72)
            ..lineTo(cap * 0.13, 0)
            ..lineTo(-cap * 0.13, 0)
            ..close(),
          Paint()..color = renk.withValues(alpha: gor));
      canvas.restore();
    }
    canvas.drawCircle(Offset.zero, cap * 0.07, Paint()..color = _altin.withValues(alpha: gor));
    canvas.restore();
  }

  @override
  bool shouldRepaint(SolenCizer e) => e.t != t;
}
