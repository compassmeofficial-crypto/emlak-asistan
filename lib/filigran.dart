import 'package:flutter/material.dart';

import 'theme.dart';

const _emblem = 'assets/logo/amblem_ikon.png';

/// Uygulama genelinde içeriğin üstüne binen, tıklamayı geçiren çok soluk logo filigranı.
/// Ekranın tam ortasında, bütünüyle görünür biçimde durur; okumayı bozmayacak kadar soluktur.
class Filigran extends StatelessWidget {
  const Filigran({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Center(
                child: Opacity(
                  key: const ValueKey('filigran'),
                  opacity: 0.07,
                  child: FractionallySizedBox(
                    widthFactor: 0.72,
                    child: Image.asset(_emblem, fit: BoxFit.fitWidth),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Boş liste ekranı: belirgin (soluk olmayan) logo ve kısa açıklama.
class BosEkran extends StatelessWidget {
  const BosEkran(this.metin, {super.key});
  final String metin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              key: const ValueKey('bos-logo'),
              opacity: 0.32,
              child: Image.asset(_emblem, width: 132, fit: BoxFit.fitWidth),
            ),
            const SizedBox(height: 12),
            Text(
              metin,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Renk.soluk, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
