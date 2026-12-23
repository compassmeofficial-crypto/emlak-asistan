import 'package:emlak_asistan/tur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (ad, r) in [
    ('altta dışarıda', const Rect.fromLTWH(0, 2000, 300, 200)),
    ('üstte dışarıda', const Rect.fromLTWH(0, -900, 300, 200)),
    ('yarısı altta', const Rect.fromLTWH(0, 700, 300, 600)),
    ('çok büyük', const Rect.fromLTWH(0, -200, 300, 1400)),
  ]) {
    testWidgets(ad, (tester) async {
      tester.view.physicalSize = const Size(411, 882);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TurKatmani(
            onBitir: () {},
            adimlar: [
              TurAdimi(
                baslik: 'Başlık',
                aciklama: 'Açıklama metni biraz uzun olabilir',
                maddeler: [for (var i = 0; i < 9; i++) (Icons.star, 'Madde numarası $i biraz uzun yazı')],
                renk: Colors.teal,
                renk2: Colors.green,
                hedef: (_) => r,
              ),
              const TurAdimi(baslik: 'b', aciklama: 'c', renk: Colors.red, renk2: Colors.red),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final d = tester.getRect(find.byKey(const ValueKey('tur-sonraki')));
      final b = tester.getRect(find.byKey(const ValueKey('tur-baslik')));
      expect(b.top >= 24, isTrue);
      expect(d.bottom <= 882 - 48, isTrue);
    });
  }
}
