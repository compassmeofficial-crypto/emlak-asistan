import 'package:emlak_asistan/filigran.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget uygulama(Widget icerik) => MaterialApp(home: Scaffold(body: Filigran(child: icerik)));

  testWidgets('logo %20 opaklıkta ortada durur, içerik üstte ve tıklanabilir', (tester) async {
    var basildi = 0;
    await tester.pumpWidget(uygulama(Align(
      alignment: Alignment.bottomRight,
      child: TextButton(onPressed: () => basildi++, child: const Text('Dokun')),
    )));
    final op = tester.widget<Opacity>(find.byKey(const ValueKey('filigran')));
    expect(op.opacity, 0.20);
    await tester.tap(find.text('Dokun'));
    expect(basildi, 1);
  });

  testWidgets('boş ekran metni logonun altında görünür, veri girince kaybolur', (tester) async {
    double metinOpaklik() => tester.widget<AnimatedOpacity>(find.byKey(const ValueKey('bos-metin'))).opacity;
    await tester.pumpWidget(uygulama(const SizedBox()));
    await tester.pump();
    expect(metinOpaklik(), 0);

    await tester.pumpWidget(uygulama(const BosEkran('Henüz mülk yok.')));
    await tester.pump();
    await tester.pump();
    expect(metinOpaklik(), 1);
    expect(find.text('Henüz mülk yok.'), findsOneWidget);

    await tester.pumpWidget(uygulama(const SizedBox()));
    await tester.pump();
    await tester.pump();
    expect(metinOpaklik(), 0);
    // Logo yerinde ve %20 kalır.
    expect(tester.widget<Opacity>(find.byKey(const ValueKey('filigran'))).opacity, 0.20);
  });

  testWidgets('seçili olmayan sekmedeki boş ekran metni göstermez', (tester) async {
    double metinOpaklik() => tester.widget<AnimatedOpacity>(find.byKey(const ValueKey('bos-metin'))).opacity;
    Widget kur(int secili) => uygulama(IndexedStack(
          index: secili,
          children: [
            SekmeGorunurlugu(aktif: secili == 0, child: const SizedBox()),
            SekmeGorunurlugu(aktif: secili == 1, child: const BosEkran('Gizli sekme yazısı')),
          ],
        ));
    await tester.pumpWidget(kur(0));
    await tester.pump();
    await tester.pump();
    expect(metinOpaklik(), 0); // 2. sekme arkada: yazısı sızmamalı

    await tester.pumpWidget(kur(1));
    await tester.pump();
    await tester.pump();
    expect(metinOpaklik(), 1);

    await tester.pumpWidget(kur(0));
    await tester.pump();
    await tester.pump();
    expect(metinOpaklik(), 0);
  });

  testWidgets('sayfa zemininde her sayfa kendi yazısını taşır (görünür olmasa da)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          Positioned.fill(
            child: Filigran(
              sayfaZemini: true,
              child: SekmeGorunurlugu(aktif: false, child: const BosEkran('Arkadaki sayfa yazısı')),
            ),
          ),
          Positioned.fill(
            child: Filigran(
              sayfaZemini: true,
              child: SekmeGorunurlugu(aktif: true, child: const BosEkran('Öndeki sayfa yazısı')),
            ),
          ),
        ]),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Arkadaki sayfa yazısı'), findsOneWidget);
    expect(find.text('Öndeki sayfa yazısı'), findsOneWidget);
  });
}
