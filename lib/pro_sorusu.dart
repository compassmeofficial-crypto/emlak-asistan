import 'dart:math';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'l10n.dart';

/// Eşleşme sonunda: karşı cihaz Pro, bu cihaz değilse "burada da Pro ister misiniz?" diye sorulur.
/// Evet → [evet] (satın alma / bize yazın). Hayır → ücretsiz planda kapalı olanlar anlatılır.
/// İkisi de Pro ise konfeti ve tebrik. Pro hiçbir yöne kendiliğinden taşınmaz.
Future<void> eslesmeProSorusu(
  BuildContext context, {
  required bool buCihazPro,
  required bool karsiPro,
  required String soru,
  required Future<void> Function() evet,
}) async {
  if (!karsiPro) return;
  if (buCihazPro) {
    OverlayEntry? k;
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      k = OverlayEntry(builder: (_) => const IgnorePointer(child: Konfeti()));
      Overlay.of(context, rootOverlay: true).insert(k);
    }
    try {
      await _pencere(context, Icons.workspace_premium_rounded, L.t('pro.tebrikler'), L.t('pro.ikisi_pro'),
          [(L.t('yedekuyari.anladim'), true)]);
    } finally {
      k?.remove();
    }
    return;
  }
  final cevap = await _pencere(context, Icons.workspace_premium_rounded, L.t('pro.eslesme_tamam'), soru,
      [(L.t('pro.hayir_sinirli'), false), (L.t('pro.evet_istiyorum'), true)]);
  if (!context.mounted) return;
  if (cevap == true) return evet();
  await _pencere(
    context,
    Icons.info_outline_rounded,
    L.t('pro.sinirli_baslik'),
    L.t('pro.sinirli_bilgi', {'m': AppState.freeMulkLimit, 'c': AppState.freeMusteriLimit, 'd': AppState.freeDegerleme}),
    [(L.t('yedekuyari.anladim'), true)],
  );
}

Future<bool?> _pencere(BuildContext context, IconData ikon, String baslik, String metin, List<(String, bool)> dugmeler) =>
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(ikon, size: 40, color: const Color(0xFFE9B94E)),
        title: Text(baslik, textAlign: TextAlign.center),
        content: SizedBox(width: 380, child: Text(metin, style: const TextStyle(height: 1.5))),
        actions: [
          for (final (yazi, deger) in dugmeler)
            deger && dugmeler.length > 1
                ? FilledButton(onPressed: () => Navigator.pop(ctx, deger), child: Text(yazi))
                : TextButton(onPressed: () => Navigator.pop(ctx, deger), child: Text(yazi)),
        ],
      ),
    );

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
