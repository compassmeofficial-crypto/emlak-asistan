import 'package:emlak_asistan/gunluk.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('günlük kaydeder, ekranda gösterir, kopyalar', (tester) async {
    String? pano;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') pano = (c.arguments as Map)['text'] as String;
      return null;
    });
    Gunluk.yaz('deneme satırı');
    await tester.pumpWidget(const MaterialApp(home: GunlukEkrani()));
    await tester.pumpAndSettle();
    expect(find.textContaining('deneme satırı'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gunluk-kopyala')));
    await tester.pumpAndSettle();
    expect(pano, contains('deneme satırı'));
    expect(pano, startsWith('Compass Pro günlüğü'));
  });
}
