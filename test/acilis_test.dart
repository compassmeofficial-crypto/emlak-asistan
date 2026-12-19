import 'package:emlak_asistan/screens/acilis_ekrani.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('açılış animasyonu oynar, süre sonunda uygulamaya geçer', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: AcilisKapisi(child: Scaffold(body: Text('ANA EKRAN'))),
    ));
    expect(find.byKey(const ValueKey('acilis-logo')), findsOneWidget);
    expect(find.text('ANA EKRAN'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200)); // yarı yol: hata vermeden çizilir
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('ANA EKRAN'), findsOneWidget);
    expect(find.byKey(const ValueKey('acilis-logo')), findsNothing);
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
    expect(find.byKey(const ValueKey('acilis-logo')), findsOneWidget);
    expect(find.text('ANA EKRAN'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
    expect(find.text('ANA EKRAN'), findsOneWidget);
  });

  testWidgets('açılış ekranı her ilerlemede çökmeden çizilir', (tester) async {
    for (final t in [0.0, 0.05, 0.2, 0.4, 0.5, 0.6, 0.75, 0.85, 0.95, 1.0]) {
      await tester.pumpWidget(MaterialApp(home: AcilisEkrani(animasyon: AlwaysStoppedAnimation<double>(t))));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 't=$t');
      expect(find.byKey(const ValueKey('acilis-logo')), findsOneWidget);
    }
  });

  testWidgets('imza yazılır: başta yok, sonda "by Raina Kara" görünür', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AcilisEkrani(animasyon: AlwaysStoppedAnimation<double>(0.3))));
    await tester.pump();
    expect(find.byKey(const ValueKey('acilis-imza')), findsNothing);
    for (final t in [0.7, 0.78, 0.85, 0.95, 1.0]) {
      await tester.pumpWidget(MaterialApp(home: AcilisEkrani(animasyon: AlwaysStoppedAnimation<double>(t))));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 't=$t');
      expect(find.byKey(const ValueKey('acilis-imza')), findsOneWidget, reason: 't=$t');
    }
    expect(find.text('by Raina Kara'), findsOneWidget);
  });
}
