import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n.dart';
import 'ortak.dart';

/// Pro açılınca: ekranda konfeti ve tebrik penceresi. Pro değilse yalnızca bilgi penceresi.
Future<void> proBildir(BuildContext context, {required bool pro, required String mesaj}) async {
  OverlayEntry? konfeti;
  if (pro && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
    konfeti = OverlayEntry(builder: (_) => const IgnorePointer(child: Konfeti()));
    Overlay.of(context, rootOverlay: true).insert(konfeti);
  }
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(pro ? Icons.workspace_premium_rounded : Icons.info_outline_rounded,
            size: 44, color: pro ? MR.altin : MR.soluk),
        title: Text(pro ? L.t('pro.tebrikler') : L.t('pro.eslesme_tamam')),
        content: SizedBox(width: 380, child: Text(mesaj, textAlign: TextAlign.center, style: const TextStyle(height: 1.45))),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('yedekuyari.anladim')))],
      ),
    );
  } finally {
    konfeti?.remove();
  }
}

/// Yukarıdan dökülen renkli kâğıt parçaları (4 saniye).
class Konfeti extends StatefulWidget {
  const Konfeti({super.key});
  @override
  State<Konfeti> createState() => _KonfetiState();
}

class _KonfetiState extends State<Konfeti> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(seconds: 4))..forward();
  final _parca = List.generate(140, (i) => _Parca(Random(i)));

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _a, builder: (_, __) => CustomPaint(size: Size.infinite, painter: _Ressam(_parca, _a.value)));
}

class _Parca {
  _Parca(Random r)
      : x = r.nextDouble(),
        gecikme = r.nextDouble() * 0.35,
        hiz = 0.7 + r.nextDouble() * 0.6,
        salin = r.nextDouble() * 6.28,
        boy = 6 + r.nextDouble() * 6,
        renk = const [Color(0xFFE9B94E), Color(0xFFF6D88A), Color(0xFF2D5599), Color(0xFFC8102E), Color(0xFF3FB37F), Colors.white][r.nextInt(6)];
  final double x, gecikme, hiz, salin, boy;
  final Color renk;
}

class _Ressam extends CustomPainter {
  _Ressam(this.parca, this.t);
  final List<_Parca> parca;
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final boya = Paint();
    for (final p in parca) {
      final z = ((t - p.gecikme) / (1 - p.gecikme)).clamp(0.0, 1.0);
      if (z <= 0) continue;
      final y = -20 + z * p.hiz * (s.height + 60);
      final x = p.x * s.width + sin(p.salin + z * 9) * 24;
      boya.color = p.renk.withValues(alpha: z > 0.85 ? (1 - z) / 0.15 : 1);
      c.save();
      c.translate(x, y);
      c.rotate(p.salin + z * 12);
      c.drawRect(Rect.fromCenter(center: Offset.zero, width: p.boy, height: p.boy * 0.5), boya);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Ressam o) => o.t != t;
}
