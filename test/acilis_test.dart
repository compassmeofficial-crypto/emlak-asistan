import 'dart:ui' show PictureRecorder;
import 'package:emlak_asistan/screens/acilis_ekrani.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('açılış animasyonu oynar, süre sonunda uygulamaya geçer', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: AcilisKapisi(child: Scaffold(body: Text('ANA EKRAN'))),
    ));
    expect(find.text(kUygulamaAdi), findsOneWidget);
    expect(find.text('ANA EKRAN'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200)); // yarı yol: hata vermeden çizilir
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('ANA EKRAN'), findsOneWidget);
    expect(find.text(kUygulamaAdi), findsNothing);
  });

  testWidgets('dokununca animasyon atlanır', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: AcilisKapisi(child: Scaffold(body: Text('ANA EKRAN'))),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(AcilisEkrani));
    await tester.pumpAndSettle();
    expect(find.text('ANA EKRAN'), findsOneWidget);
  });

  testWidgets('animasyonları azalt açık olsa da açılış ekranı gösterilir', (tester) async {
    await tester.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: MaterialApp(home: AcilisKapisi(child: Scaffold(body: Text('ANA EKRAN')))),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(kUygulamaAdi), findsOneWidget);
    expect(find.text('ANA EKRAN'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
    expect(find.text('ANA EKRAN'), findsOneWidget);
  });

  test('logo çizicisi her ilerlemede çökmeden çizer', () {
    for (final t in [0.0, 0.1, 0.3, 0.5, 0.7, 0.9, 0.95, 1.0]) {
      final rec = PictureRecorderHelper.record(AcilisLogoPainter(t));
      expect(rec, isTrue);
    }
  });
}

class PictureRecorderHelper {
  static bool record(CustomPainter p) {
    final r = PictureRecorder();
    p.paint(Canvas(r), const Size(240, 240));
    r.endRecording();
    return true;
  }
}
