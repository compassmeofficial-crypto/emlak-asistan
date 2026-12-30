import 'dart:io';

import 'package:flutter/material.dart';

import 'foto.dart';

/// Yuvarlak profil resmi. Pro'da altın çerçeve, üzerinden geçen parlama ve altında PRO rozeti;
/// ücretsiz planda gümüş çerçeve. Resim yoksa kişi simgesi gösterilir.
class ProfilResmi extends StatefulWidget {
  const ProfilResmi({super.key, required this.ad, this.boyut = 56, this.pro = false});

  /// Uygulama klasöründeki dosya adı; boşsa simge.
  final String ad;
  final double boyut;
  final bool pro;

  @override
  State<ProfilResmi> createState() => _ProfilResmiState();
}

class _ProfilResmiState extends State<ProfilResmi> with SingleTickerProviderStateMixin {
  static const _altin = [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A), Color(0xFFFFE9A8)];
  static const _gumus = [Color(0xFFF1F4F8), Color(0xFFB9C3D0), Color(0xFF8592A3), Color(0xFFD6DDE6), Color(0xFFF1F4F8)];
  late final AnimationController _parla = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  void _ayarla() {
    final dur = !widget.pro || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (dur) {
      _parla.stop();
    } else if (!_parla.isAnimating) {
      _parla.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ayarla();
  }

  @override
  void didUpdateWidget(ProfilResmi eski) {
    super.didUpdateWidget(eski);
    _ayarla();
  }

  @override
  void dispose() {
    _parla.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boyut = widget.boyut, ad = widget.ad, pro = widget.pro;
    final ic = boyut - 6;
    Widget simge() => Icon(Icons.person_rounded, size: ic * 0.55, color: pro ? const Color(0xFFFFE9A8) : const Color(0xFFDDE4EE));
    final resim = ClipOval(
      child: Container(
        color: const Color(0xFF13305E),
        alignment: Alignment.center,
        child: ad.isEmpty || !FotoDeposu.destekli
            ? simge()
            : ValueListenableBuilder<int>(
                // Resim dosyası eşitlemeyle sonradan gelirse yeniden çizilir.
                valueListenable: FotoDeposu.surum,
                builder: (context, surum, _) => FutureBuilder<File>(
                  future: FotoDeposu.dosya(ad),
                  builder: (context, snap) => snap.data == null
                      ? simge()
                      : Image.file(snap.data!,
                          key: ValueKey('$ad#$surum'),
                        width: ic,
                        height: ic,
                        fit: BoxFit.cover,
                        cacheWidth: (ic * 3).round(),
                          errorBuilder: (_, __, ___) => simge()),
                ),
              ),
      ),
    );
    final cerceve = AnimatedBuilder(
      animation: _parla,
      builder: (context, cocuk) => Container(
        width: boyut,
        height: boyut,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: pro ? _altin : _gumus, transform: GradientRotation(_parla.value * 6.2832)),
          boxShadow: pro ? [BoxShadow(color: const Color(0xFFE9B94E).withValues(alpha: 0.55), blurRadius: 12)] : null,
        ),
        child: Stack(fit: StackFit.expand, children: [
          cocuk!,
          // Pro parlaması: resmin üzerinden çapraz geçen ince ışık.
          if (pro && _parla.isAnimating)
            ClipOval(
              child: IgnorePointer(
                child: FractionalTranslation(
                  translation: Offset(_parla.value * 3 - 1.5, 0),
                  child: Transform.rotate(
                    angle: 0.5,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)], stops: [0.35, 0.5, 0.65]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      child: resim,
    );
    if (!pro) return cerceve;
    return Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
      cerceve,
      Positioned(
        bottom: -boyut * 0.08,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: boyut * 0.1, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(colors: [Color(0xFFF6D88A), Color(0xFFE9B94E), Color(0xFFB98A2C)]),
            border: Border.all(color: const Color(0xFF0B1F3A), width: 1.5),
          ),
          child: Text('PRO',
              style: TextStyle(
                  color: const Color(0xFF0B1F3A),
                  fontWeight: FontWeight.w800,
                  fontSize: (boyut * 0.13).clamp(9, 14).toDouble(),
                  letterSpacing: 1.2)),
        ),
      ),
    ]);
  }
}

/// Profil resmini tam ekranda gösterir; parmakla yakınlaştırılır, dokununca kapanır.
Future<void> profilResmiBuyut(BuildContext context, String ad) async {
  if (ad.isEmpty || !FotoDeposu.destekli) return;
  final f = await FotoDeposu.dosya(ad);
  if (!context.mounted || !await f.exists() || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0xE6000000),
    builder: (ctx) => GestureDetector(
      onTap: () => Navigator.pop(ctx),
      child: Center(
        child: InteractiveViewer(
          maxScale: 4,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(f, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    ),
  );
}
