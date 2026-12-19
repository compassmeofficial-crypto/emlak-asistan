import 'package:flutter/material.dart';

import 'theme.dart';

const _emblem = 'assets/logo/amblem_ikon.png';

/// Ekranda şu an görünen boş-ekran (BosEkran) sayısı. Sıfırdan büyükse filigran gizlenir.
final ValueNotifier<int> _gorunenBosEkran = ValueNotifier<int>(0);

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
                child: ValueListenableBuilder<int>(
                  valueListenable: _gorunenBosEkran,
                  builder: (context, n, child) => AnimatedOpacity(
                    key: const ValueKey('filigran'),
                    // Boş ekran görünürken kendi belirgin logosu var: filigran çakışmasın diye kapanır.
                    opacity: n > 0 ? 0 : 0.07,
                    duration: const Duration(milliseconds: 250),
                    child: child,
                  ),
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

/// Boş liste ekranı: belirgin (soluk olmayan) logo ve kısa açıklama. Görünürken filigranı kapatır.
class BosEkran extends StatefulWidget {
  const BosEkran(this.metin, {super.key});
  final String metin;

  @override
  State<BosEkran> createState() => _BosEkranState();
}

class _BosEkranState extends State<BosEkran> {
  bool _sayildi = false;

  void _ayarla(bool gorunur) {
    if (gorunur == _sayildi) return;
    _sayildi = gorunur;
    // Build sırasında dinleyicileri tetiklememek için kare sonrasına ertele.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _gorunenBosEkran.value += gorunur ? 1 : -1;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // IndexedStack'te görünmeyen sekmelerin ticker'ları kapalıdır: yalnızca görünen sayılır.
    _ayarla(TickerMode.of(context));
  }

  @override
  void dispose() {
    if (_sayildi) {
      _sayildi = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _gorunenBosEkran.value -= 1;
      });
    }
    super.dispose();
  }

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
              widget.metin,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Renk.soluk, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
