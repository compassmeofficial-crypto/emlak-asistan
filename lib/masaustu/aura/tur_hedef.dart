import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../app_state.dart';

/// Turda Aura'nın gösterdiği yer; ekrandaki konumu buradan bulunur.
class TurHedef extends StatelessWidget {
  const TurHedef(this.ad, {super.key, required this.child});
  final String ad;
  final Widget child;

  static final _anahtar = <String, GlobalKey>{};
  static GlobalKey _k(String ad) => _anahtar.putIfAbsent(ad, () => GlobalKey(debugLabel: 'tur-$ad'));

  /// Hedefin [kok] içindeki yeri; ekranda yoksa null.
  static Rect? yer(String ad, RenderBox kok) {
    final o = _k(ad).currentContext?.findRenderObject();
    if (o is! RenderBox || !o.attached || !o.hasSize || o.size.isEmpty) return null;
    return o.localToGlobal(Offset.zero, ancestor: kok) & o.size;
  }

  static BuildContext? baglam(String ad) => _k(ad).currentContext;

  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _k(ad), child: child);
}

/// Tur sürüyor mu ve sürerken gösterilen örnek ofis (gerçek kayıt yoksa).
class TurDurumu {
  static final acik = ValueNotifier<bool>(false);
  static final ornek = ValueNotifier<AppState?>(null);

  /// Aura'nın bulunduğu durak.
  static final durak = ValueNotifier<String>('');

  /// Testlerde fare tepkileri arasında beklenmez.
  @visibleForTesting
  static bool sinamaBeklemesiz = false;

  static void kapat() {
    acik.value = false;
    ornek.value = null;
    durak.value = '';
  }
}
