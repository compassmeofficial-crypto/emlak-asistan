import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'main.dart' show kSurum;
import 'tel/tel_istemci.dart';
import 'theme.dart';
import 'widgets.dart';

/// Uygulama açıldığından beri olanların kaydı (yalnızca bellekte, telefondan dışarı çıkmaz).
/// Profil'de sürüm yazısına 7 kez dokununca açılan gizli ekranda görünür ve kopyalanır.
class Gunluk {
  static const _enCok = 3000;
  static final _satirlar = ListQueue<String>();
  static DateTime _acilis = DateTime.now();

  static void yaz(String metin) {
    final t = DateTime.now();
    String iki(int n) => n.toString().padLeft(2, '0');
    _satirlar.add('${iki(t.hour)}:${iki(t.minute)}:${iki(t.second)}.${t.millisecond.toString().padLeft(3, '0')} $metin');
    while (_satirlar.length > _enCok) {
      _satirlar.removeFirst();
    }
  }

  /// Hataları ve debugPrint çıktısını yakalamaya başlar; main() içinde ilk iş çağrılır.
  static void baslat() {
    _acilis = DateTime.now();
    yaz('Uygulama açıldı · sürüm $kSurum · ${defaultTargetPlatform.name}');
    final eskiPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {
      if (m != null) yaz(m);
      eskiPrint(m, wrapWidth: wrapWidth);
    };
    final eskiHata = FlutterError.onError;
    FlutterError.onError = (d) {
      yaz('HATA ${d.exceptionAsString()}\n${d.stack ?? ''}'.trimRight());
      eskiHata?.call(d);
    };
    final eskiPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      yaz('HATA $e\n$st'.trimRight());
      return eskiPlatform?.call(e, st) ?? false;
    };
  }

  static int get sayi => _satirlar.length;

  static Future<String> metin() async {
    final cihaz = await TelIstemci.telefonAdi().catchError((_) => '?');
    final b = StringBuffer()
      ..writeln('Compass Pro günlüğü')
      ..writeln('Sürüm: $kSurum · Cihaz: $cihaz · Dil: ${L.kod}')
      ..writeln('Açılış: $_acilis · Şimdi: ${DateTime.now()}')
      ..writeln('---');
    for (final s in _satirlar) {
      b.writeln(s);
    }
    return b.toString();
  }
}

class GunlukEkrani extends StatefulWidget {
  const GunlukEkrani({super.key});

  @override
  State<GunlukEkrani> createState() => _GunlukEkraniState();
}

class _GunlukEkraniState extends State<GunlukEkrani> {
  late Future<String> _metin = Gunluk.metin();

  Future<void> _kopyala() async {
    final m = await Gunluk.metin();
    await Clipboard.setData(ClipboardData(text: m));
    if (mounted) snack(context, L.t('gunluk.kopyalandi'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L.t('gunluk.baslik')),
        actions: [
          IconButton(
            tooltip: L.t('gunluk.yenile'),
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _metin = Gunluk.metin()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('gunluk-kopyala'),
        onPressed: _kopyala,
        icon: const Icon(Icons.copy),
        label: Text(L.t('gunluk.kopyala')),
      ),
      body: FutureBuilder<String>(
        future: _metin,
        builder: (_, s) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          child: SelectableText(
            s.data ?? '',
            style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.35, color: Renk.lacivert),
          ),
        ),
      ),
    );
  }
}
