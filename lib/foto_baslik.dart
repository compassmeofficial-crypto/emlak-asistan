import 'package:flutter/material.dart';

import 'theme.dart';

/// Sekme sayfalarının üstündeki fotoğraflı şerit. Fotoğraf Unsplash'tan (Unsplash Lisansı) çalışma
/// anında yüklenir; internet yoksa ya da yüklenemezse sekmenin renkli gradyanı görünür.
class FotoBaslik extends StatelessWidget {
  const FotoBaslik({
    super.key,
    required this.foto,
    required this.fotografci,
    required this.metin,
    required this.simge,
    required this.renk,
    required this.renk2,
    this.yatay = 16,
  });

  /// images.unsplash.com üzerindeki fotoğraf kimliği (photo-...).
  final String foto;
  final String fotografci;
  final String metin;
  final IconData simge;
  final Color renk;
  final Color renk2;
  final double yatay; // dış yan boşluk (sayfa zaten kenar boşluğu veriyorsa 0)

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final w = (MediaQuery.sizeOf(context).width * dpr).round().clamp(400, 1400);
    final url = 'https://images.unsplash.com/$foto?auto=format&fit=crop&crop=entropy&w=$w&h=${(w * 0.3).round()}&q=75';
    final yedek = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [renk, renk2],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.85, 0),
        child: Icon(simge, size: 64, color: Colors.white.withValues(alpha: 0.25)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(yatay, 4, yatay, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 92,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              yedek,
              Image.network(
                url,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 400),
                  child: child,
                ),
                errorBuilder: (context, e, s) => const SizedBox.shrink(),
              ),
              // Metnin okunması için soldan koyulaşan lacivert perde.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Renk.lacivert.withValues(alpha: 0.82),
                      Renk.lacivert.withValues(alpha: 0.15),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 3,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE9B94E),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          metin,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: Yazi.serif,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                            height: 1.2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 4,
                child: Text(
                  'Fotoğraf: $fotografci / Unsplash',
                  style: TextStyle(fontSize: 9, color: Colors.white.withValues(alpha: 0.75)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
