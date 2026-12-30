// Kurulum programının açılış animasyonu: uygulamanın kendi açılış ekranı (AcilisEkrani) kare kare
// resme çevrilir. Animasyon değişirse kurulumunki de kendiliğinden değişir.
// Çalıştırma: flutter test tool/kurulum/kareler_test.dart  → build/kurulum/kareler/000.png ...
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/screens/acilis_ekrani.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const kareSn = 15;
const genislik = 900.0, yukseklik = 560.0, olcek = 0.8;

void main() {
  testWidgets('kareler', (t) async {
    t.view.physicalSize = const Size(genislik, yukseklik);
    t.view.devicePixelRatio = olcek;
    addTearDown(t.view.reset);
    final d = Directory('build/kurulum/kareler');
    if (d.existsSync()) d.deleteSync(recursive: true);
    d.createSync(recursive: true);
    await t.runAsync(() async {
      final f = File('assets/fonts/GreatVibes-Regular.ttf').readAsBytesSync();
      await (FontLoader('GreatVibes')..addFont(Future.value(ByteData.sublistView(f)))).load();
    });
    final ilerleme = ValueNotifier<double>(0);
    final sinir = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: sinir,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ValueListenableBuilder<double>(
          valueListenable: ilerleme,
          builder: (_, v, __) => AcilisEkrani(animasyon: AlwaysStoppedAnimation(v)),
        ),
      ),
    ));
    await t.runAsync(() async {
      for (final a in ['zemin', 'amblem', 'yazi']) {
        await precacheImage(AssetImage('assets/logo/$a.png'), sinir.currentContext!);
      }
    });
    final n = kAcilisSuresi.inMilliseconds * kareSn ~/ 1000;
    for (var i = 0; i <= n; i++) {
      ilerleme.value = i / n;
      await t.pump();
      await t.pump();
      await t.runAsync(() async {
        final r = await (sinir.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: olcek);
        final b = (await r.toByteData(format: ui.ImageByteFormat.png))!;
        await File('${d.path}/${'$i'.padLeft(3, '0')}.png').writeAsBytes(b.buffer.asUint8List());
        r.dispose();
      });
    }
    expect(t.takeException(), isNull);
    expect(d.listSync(), hasLength(n + 1));
  });
}
