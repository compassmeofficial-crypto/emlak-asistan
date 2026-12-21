import 'package:emlak_asistan/tur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final a = GlobalKey();
  final b = GlobalKey();

  Widget kur({required VoidCallback onBitir, void Function(int, TurAdimi)? onAdim}) {
    return MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                const SizedBox(height: 60),
                Container(key: a, width: 200, height: 60, color: Colors.blue),
                const Spacer(),
                Container(key: b, width: 200, height: 60, color: Colors.green),
                const SizedBox(height: 20),
              ],
            ),
            Positioned.fill(
              child: TurKatmani(
                onBitir: onBitir,
                onAdim: onAdim,
                adimlar: [
                  const TurAdimi(baslik: 'Hoş geldin', aciklama: 'Başlangıç', sekme: 0),
                  TurAdimi(
                    baslik: 'Üstteki kutu',
                    aciklama: 'A',
                    simge: Icons.star,
                    hedef: (k) => anahtardanRect(a, k),
                    sekme: 1,
                  ),
                  TurAdimi(
                    baslik: 'Alttaki kutu',
                    aciklama: 'B',
                    simge: Icons.home,
                    hedef: (k) => anahtardanRect(b, k),
                    sekme: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String baslik(WidgetTester t) => t.widget<Text>(find.byKey(const ValueKey('tur-baslik'))).data!;

  testWidgets('adımlar sırayla ilerler, geri döner ve Bitir ile kapanır', (tester) async {
    var bitti = 0;
    final sekmeler = <int>[];
    await tester.pumpWidget(kur(onBitir: () => bitti++, onAdim: (i, ad) => sekmeler.add(ad.sekme ?? -1)));
    await tester.pumpAndSettle();
    expect(baslik(tester), 'Hoş geldin');
    expect(find.byKey(const ValueKey('tur-onceki')), findsNothing); // ilk adımda Önceki yok

    await tester.tap(find.byKey(const ValueKey('tur-sonraki')));
    await tester.pumpAndSettle();
    expect(baslik(tester), 'Üstteki kutu');
    expect(find.byKey(const ValueKey('tur-onceki')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tur-onceki')));
    await tester.pumpAndSettle();
    expect(baslik(tester), 'Hoş geldin');

    await tester.tap(find.byKey(const ValueKey('tur-sonraki')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-sonraki')));
    await tester.pumpAndSettle();
    expect(baslik(tester), 'Alttaki kutu');
    expect(find.text('Bitir'), findsOneWidget);
    expect(find.byKey(const ValueKey('tur-gec')), findsNothing); // son adımda Geç yok
    expect(bitti, 0);

    await tester.tap(find.byKey(const ValueKey('tur-sonraki')));
    await tester.pump();
    expect(bitti, 1);
    // Sekme bildirimi: 0, 1, 0, 1, 2 sırasıyla.
    expect(sekmeler, [0, 1, 0, 1, 2]);
  });

  testWidgets('Geç turu hemen kapatır', (tester) async {
    var bitti = 0;
    await tester.pumpWidget(kur(onBitir: () => bitti++));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-gec')));
    await tester.pump();
    expect(bitti, 1);
  });

  testWidgets('hedef olan adımda kart hedefin altında ya da üstünde, ekran içinde durur', (tester) async {
    await tester.pumpWidget(kur(onBitir: () {}));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tur-sonraki'))); // üstteki kutu
    await tester.pumpAndSettle();
    final hedefA = tester.getRect(find.byKey(a));
    final kart1 = tester.getRect(find.byKey(const ValueKey('tur-baslik')));
    expect(kart1.top, greaterThan(hedefA.bottom)); // üstteki hedefin altında

    await tester.tap(find.byKey(const ValueKey('tur-sonraki'))); // alttaki kutu
    await tester.pumpAndSettle();
    final hedefB = tester.getRect(find.byKey(b));
    final kart2 = tester.getRect(find.byKey(const ValueKey('tur-baslik')));
    expect(kart2.bottom, lessThan(hedefB.top)); // alttaki hedefin üstünde
    expect(kart2.top, greaterThanOrEqualTo(0));
  });

  testWidgets('tur açıkken alttaki widget tıklamaları yutulur', (tester) async {
    var basildi = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          Align(
            alignment: Alignment.topCenter,
            child: TextButton(onPressed: () => basildi++, child: const Text('Alttaki')),
          ),
          Positioned.fill(
            child: TurKatmani(
              onBitir: () {},
              adimlar: const [TurAdimi(baslik: 'X', aciklama: 'Y')],
            ),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alttaki'), warnIfMissed: false);
    expect(basildi, 0);
  });

  testWidgets('karşılama: 6 sayfa, Sonraki ile ilerler, son sayfada Turu başlat döner', (tester) async {
    KarsilamaSonucu? sonuc;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => sonuc = await Navigator.push<KarsilamaSonucu>(
                  context, MaterialPageRoute(builder: (_) => const KarsilamaSayfalari())),
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    expect(find.text('Compass Pro\'ya hoş geldin'), findsOneWidget);
    expect(find.byKey(const ValueKey('karsilama-geri')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(find.text('Mülk ve müşterini yönet'), findsOneWidget);
    expect(find.byKey(const ValueKey('karsilama-geri')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(find.text('Değerle, planla, sun'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(find.text('Hatırlatır, eşleştirir, paylaşır'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(find.text('Canlı piyasa'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(find.text('Yabancı alıcıya hazır'), findsOneWidget);
    expect(find.text('Turu başlat'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('karsilama-sonraki')));
    await tester.pumpAndSettle();
    expect(sonuc, KarsilamaSonucu.turuBaslat);
  });

  testWidgets('karşılamada Geç, atla sonucunu döner', (tester) async {
    KarsilamaSonucu? sonuc;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => sonuc = await Navigator.push<KarsilamaSonucu>(
                  context, MaterialPageRoute(builder: (_) => const KarsilamaSayfalari())),
              child: const Text('Aç'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('karsilama-gec')));
    await tester.pumpAndSettle();
    expect(sonuc, KarsilamaSonucu.atla);
  });
}
