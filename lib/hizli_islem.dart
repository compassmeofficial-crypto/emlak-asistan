import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'arac_kaydi.dart';
import 'l10n.dart';

/// Bugün ekranındaki altın (+) düğmesi: basınca ekran kararır, sık kullanılan işler
/// etiketleriyle sırayla yukarı doğru açılır. Dışarı dokununca kapanır.
class HizliIslemDugmesi extends StatelessWidget {
  const HizliIslemDugmesi({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'hizli-islem',
      tooltip: L.t('arac.hizli_islem'),
      onPressed: () {
        final kutu = context.findRenderObject() as RenderBox?;
        final yer = kutu == null ? null : kutu.localToGlobal(Offset.zero, ancestor: Overlay.maybeOf(context)?.context.findRenderObject()) & kutu.size;
        Navigator.of(context).push(PageRouteBuilder<void>(
          opaque: false,
          barrierDismissible: true,
          transitionDuration: const Duration(milliseconds: 380),
          reverseTransitionDuration: const Duration(milliseconds: 240),
          pageBuilder: (ctx, a, _) =>
              _HizliIslemKatmani(animasyon: a, dugme: yer, s: context.read<AppState>(), ana: context),
        ));
      },
      child: const Icon(Icons.bolt_rounded, size: 30),
    );
  }
}

class _HizliIslemKatmani extends StatelessWidget {
  const _HizliIslemKatmani({required this.animasyon, required this.dugme, required this.s, required this.ana});
  final Animation<double> animasyon;
  final Rect? dugme;
  final AppState s;

  /// Menü kapandıktan sonra işi açmak için Bugün ekranının bağlamı (katmanınki kapanınca geçersiz olur).
  final BuildContext ana;

  @override
  Widget build(BuildContext context) {
    final boy = MediaQuery.of(context).size;
    final d = dugme ?? Rect.fromLTWH(boy.width - 72, boy.height - 150, 56, 56);
    final islemler = [for (final id in hizliIslemler) aracBul(id)!];
    return Stack(children: [
      Positioned.fill(
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: FadeTransition(
            opacity: animasyon,
            child: Container(color: const Color(0xCC07152B)),
          ),
        ),
      ),
      // İşler: düğmenin üstünde, sağa hizalı, alttan yukarı sırayla belirir.
      Positioned(
        right: boy.width - d.right,
        bottom: boy.height - d.top + 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = islemler.length - 1; i >= 0; i--)
              _Oge(
                arac: islemler[i],
                animasyon: CurvedAnimation(
                  parent: animasyon,
                  curve: Interval(0.08 * i, (0.08 * i + 0.6).clamp(0, 1), curve: Curves.easeOutBack),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  if (ana.mounted) await islemler[i].ac(ana, s);
                },
              ),
          ],
        ),
      ),
      // Kapatma düğmesi (+ simgesi döner).
      Positioned.fromRect(
        rect: d,
        child: RotationTransition(
          turns: Tween(begin: 0.0, end: 0.125).animate(CurvedAnimation(parent: animasyon, curve: Curves.easeOut)),
          child: FloatingActionButton(
            heroTag: 'hizli-islem-kapat',
            onPressed: () => Navigator.pop(context),
            child: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ),
    ]);
  }
}

class _Oge extends StatelessWidget {
  const _Oge({required this.arac, required this.animasyon, required this.onTap});
  final Arac arac;
  final Animation<double> animasyon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: animasyon,
      alignment: Alignment.centerRight,
      child: FadeTransition(
        opacity: animasyon.drive(Tween(begin: 0.0, end: 1.0)),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(30),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1F3A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x99E9B94E)),
                  ),
                  child: Text(arac.ad,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5)),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.lerp(arac.renk, Colors.white, 0.25)!, arac.renk],
                    ),
                    border: Border.all(color: const Color(0xFFE9B94E), width: 2),
                    boxShadow: [BoxShadow(color: arac.renk.withValues(alpha: 0.6), blurRadius: 14)],
                  ),
                  child: Icon(arac.ikon, color: Colors.white),
                ),
                const SizedBox(width: 3),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
