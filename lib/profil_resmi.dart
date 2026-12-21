import 'dart:io';

import 'package:flutter/material.dart';

import 'foto.dart';

/// Altın çerçeveli yuvarlak profil resmi. Resim yoksa kişi simgesi gösterilir.
class ProfilResmi extends StatelessWidget {
  const ProfilResmi({super.key, required this.ad, this.boyut = 56});

  /// Uygulama klasöründeki dosya adı; boşsa simge.
  final String ad;
  final double boyut;

  @override
  Widget build(BuildContext context) {
    final ic = boyut - 6;
    Widget simge() => Icon(Icons.person_rounded, size: ic * 0.55, color: const Color(0xFFFFE9A8));
    return Container(
      width: boyut,
      height: boyut,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const SweepGradient(
          colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A), Color(0xFFFFE9A8)],
        ),
        boxShadow: [BoxShadow(color: const Color(0xFFE9B94E).withValues(alpha: 0.55), blurRadius: 12)],
      ),
      child: ClipOval(
        child: Container(
          color: const Color(0xFF13305E),
          alignment: Alignment.center,
          child: ad.isEmpty || !FotoDeposu.destekli
              ? simge()
              : FutureBuilder<File>(
                  future: FotoDeposu.dosya(ad),
                  builder: (context, snap) => snap.data == null
                      ? simge()
                      : Image.file(snap.data!,
                          key: ValueKey(ad),
                          width: ic,
                          height: ic,
                          fit: BoxFit.cover,
                          cacheWidth: (ic * 3).round(),
                          errorBuilder: (_, __, ___) => simge()),
                ),
        ),
      ),
    );
  }
}
