// Kurulumun sonunda karşılayan Aura fareyi fark eder; "Başlayalım" düğmesi bundan etkilenmez.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/aura/aura_oynatici.dart';
import 'package:emlak_asistan/masaustu/kurulum/kurulum_sahne.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Doluysa kareler buraya yazılır.
final _resim = Platform.environment['RESIM_KLASORU'] ?? '';

void main() {
  testWidgets('karşılayan Aura fareye tepki verir, düğme çalışır', (t) async {
    t.view.physicalSize = KurulumSahnesi.olcu;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (_resim.isNotEmpty) {
      await t.runAsync(() async {
        for (final a in ['DejaVu', 'Roboto', 'Segoe UI']) {
          final l = FontLoader(a);
          for (final x in ['assets/fonts/DejaVuSans.ttf', 'assets/fonts/DejaVuSans-Bold.ttf']) {
            l.addFont(Future.value(ByteData.sublistView(File(x).readAsBytesSync())));
          }
          await l.load();
        }
      });
    }
    var basladi = false;
    Offset? fare;
    var no = 0, cek = false;
    final ekran = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: ekran,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: KurulumSahnesi(ilerleme: ValueNotifier(1), onBasla: () => basladi = true)),
        ),
      ),
    );
    Future<void> kare() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 6)));
      await t.pump(const Duration(milliseconds: 33));
      if (_resim.isEmpty || !cek) return;
      await t.runAsync(() async {
        final r = await (ekran.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final p = ui.PictureRecorder();
        final c = Canvas(p)..drawImage(r, Offset.zero, Paint());
        if (fare case final k?) {
          final y =
              Path()..addPolygon([
                for (final (a, b) in [(0, 0), (0, 22), (5.5, 17), (9.5, 26), (13, 24.4), (9.2, 15.8), (16, 15.6)])
                  k + Offset(a.toDouble(), b.toDouble()),
              ], true);
          c.drawPath(y, Paint()..color = Colors.white);
          c.drawPath(
            y,
            Paint()
              ..color = Colors.black
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3,
          );
        }
        final i = await p.endRecording().toImage(r.width, r.height);
        await File(
          '$_resim/${(no++).toString().padLeft(4, '0')}.png',
        ).writeAsBytes((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    Future<void> kadar(bool Function() f, String ne) async {
      for (var i = 0; i < 1500 && !f(); i++) {
        await kare();
      }
      expect(f(), isTrue, reason: ne);
    }

    Future<void> bekle(double sn) async {
      for (var i = 0; i < sn * 30; i++) {
        await kare();
      }
    }

    await kadar(() => find.text(L.t('kur.basla')).evaluate().isNotEmpty, 'karşılar');
    final o = AuraOynatici.sinamaSon!;
    final g = await t.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: const Offset(700, 60));
    addTearDown(g.removePointer);
    fare = const Offset(700, 60);
    Future<void> git(Offset h) async {
      final b = fare!;
      for (var i = 1; i <= 24; i++) {
        fare = Offset.lerp(b, h, Curves.easeInOut.transform(i / 24))!;
        await g.moveTo(fare!);
        await kare();
      }
    }

    // Aura daha el sallarken gelen fare orada durur.
    cek = true;
    await git(const Offset(135, 370));
    await kadar(() => o.klip == 'sinek1' && find.text(L.t('aura.kis')).evaluate().isNotEmpty, 'kış kış');
    await kadar(() => o.klip == 'dinlen', 'dinlenir');
    await bekle(3);
    expect(o.klip, 'dinlen', reason: 'duran fareye yeniden tepki vermez');
    expect(o.ters, isFalse);
    await git(const Offset(400, 200));
    await git(const Offset(70, 300));
    await kadar(() => find.text(L.t('aura.uzak_tut')).evaluate().isNotEmpty, 'uzak tut');
    await kadar(() => o.klip == 'dinlen', 'dinlenir');
    expect(o.ters, isFalse, reason: 'yeniden balona döner');
    // Düğmenin üstünde beklemek tepki saymaz.
    final d = t.getCenter(find.text(L.t('kur.basla')));
    await git(const Offset(70, 60));
    await git(const Offset(700, 60));
    await git(d);
    await bekle(1);
    expect(o.klip, 'dinlen');
    await t.tapAt(d);
    expect(basladi, isTrue);
    await t.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 8)));
}
