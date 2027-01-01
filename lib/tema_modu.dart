import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'theme.dart';

/// Kullanıcının görünüm seçimi: cihaz ayarını izle, hep aydınlık ya da hep karanlık.
enum TemaSecimi { sistem, aydinlik, karanlik }

/// Seçimi tutar, telefona kaydeder ve dinleyenleri (MaterialApp) uyarır.
class TemaModu extends ChangeNotifier {
  TemaModu._();

  static final TemaModu ornek = TemaModu._();

  TemaSecimi _secim = TemaSecimi.sistem;
  static TemaSecimi get secim => ornek._secim;

  static ThemeMode get themeMode => switch (ornek._secim) {
        TemaSecimi.sistem => ThemeMode.system,
        TemaSecimi.aydinlik => ThemeMode.light,
        TemaSecimi.karanlik => ThemeMode.dark,
      };

  static Future<File?> _dosya() async {
    if (kIsWeb) return null;
    try {
      final d = await getApplicationSupportDirectory();
      return File('${d.path}${Platform.pathSeparator}tema.txt');
    } catch (_) {
      return null;
    }
  }

  /// Uygulama açılırken çağrılır: kayıtlı seçim yoksa cihaz ayarı izlenir.
  static Future<void> baslat() async {
    try {
      final f = await _dosya();
      if (f != null && await f.exists()) {
        final ad = (await f.readAsString()).trim();
        ornek._secim = TemaSecimi.values.firstWhere((e) => e.name == ad,
            orElse: () => TemaSecimi.sistem);
      }
    } catch (_) {}
  }

  static Future<void> sec(TemaSecimi yeni) async {
    if (yeni == ornek._secim) return;
    ornek._secim = yeni;
    ornek.notifyListeners();
    try {
      final f = await _dosya();
      if (f != null) await f.writeAsString(yeni.name);
    } catch (_) {}
  }
}

/// MaterialApp'in `builder`ında kullanılır: etkin parlaklığı [Renk.koyu] bayrağına yazar ve tema
/// değişince tüm ağacı yeniden kurar (renkler `Renk` getter'larından okunduğu için, kendiliğinden
/// yenilenmeyen ekranlar da yeni renkleri alsın). Gezinme durumu korunur.
class TemaKoprusu extends StatefulWidget {
  const TemaKoprusu({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  State<TemaKoprusu> createState() => _TemaKoprusuState();
}

class _TemaKoprusuState extends State<TemaKoprusu> {
  (bool, bool)? _onceki;

  static void _yenile(Element e) {
    e.markNeedsBuild();
    e.visitChildren(_yenile);
  }

  @override
  Widget build(BuildContext context) {
    final koyu = Theme.of(context).brightness == Brightness.dark;
    Renk.koyu = koyu;
    final simdi = (koyu, Renk.desenli);
    if (_onceki != null && _onceki != simdi) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _yenile(context as Element);
      });
    }
    _onceki = simdi;
    return widget.builder(context);
  }
}
