import 'package:emlak_asistan/filigran.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('filigran içeriğin üstünde durur ve dokunmayı engellemez', (tester) async {
    var basildi = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Filigran(
          child: Align(
            alignment: Alignment.bottomRight,
            child: TextButton(onPressed: () => basildi++, child: const Text('Dokun')),
          ),
        ),
      ),
    ));
    expect(find.byKey(const ValueKey('filigran')), findsOneWidget);
    await tester.tap(find.text('Dokun'));
    expect(basildi, 1);
  });

  testWidgets('boş ekran logo ve metni gösterir', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BosEkran('Henüz mülk yok.'))));
    expect(find.byKey(const ValueKey('bos-logo')), findsOneWidget);
    expect(find.text('Henüz mülk yok.'), findsOneWidget);
  });

  testWidgets('boş ekran görünürken filigran kapanır, kalkınca geri gelir', (tester) async {
    double opaklik() => tester.widget<AnimatedOpacity>(find.byKey(const ValueKey('filigran'))).opacity;
    Widget uygulama(bool bos) => MaterialApp(
          home: Scaffold(body: Filigran(child: bos ? const BosEkran('Henüz mülk yok.') : const SizedBox())),
        );
    await tester.pumpWidget(uygulama(false));
    await tester.pump();
    expect(opaklik(), 0.07);
    await tester.pumpWidget(uygulama(true));
    await tester.pump();
    await tester.pump();
    expect(opaklik(), 0);
    await tester.pumpWidget(uygulama(false));
    await tester.pump();
    await tester.pump();
    expect(opaklik(), 0.07);
  });
}
