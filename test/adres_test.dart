import 'dart:io';

import 'package:emlak_asistan/adres.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:emlak_asistan/widgets.dart';

void main() {
  final a = Adres.coz(File('assets/data/adres.json').readAsStringSync());

  test('81 il, çok sayıda ilçe ve mahalle yüklenir', () {
    expect(a.ilAdlari.length, 81);
    expect(a.ilAdlari, containsAll(['İstanbul', 'Iğdır', 'Muğla', 'Şanlıurfa']));
  });

  test('ilçe ve mahalle adları ile göre gelir, yazım büyük/küçük harfe duyarsızdır', () {
    expect(a.ilceAdlari('Muğla'), contains('Bodrum'));
    expect(a.ilceAdlari('MUĞLA'), contains('Bodrum'));
    expect(a.mahalleAdlari('Muğla', 'Bodrum'), containsAll(['Bitez', 'Yalıkavak']));
    expect(a.mahalleAdlari('İstanbul', 'Kadıköy'), contains('Caferağa'));
    expect(a.ilceAdlari('Yok Diye Bir İl'), isEmpty);
    expect(a.mahalleAdlari('Muğla', 'Yok'), isEmpty);
  });

  test('filtrele: başlayanlar önce, sonra içerenler; boş yazıda ilk birkaçı', () {
    final l = ['Bitez', 'Gümbet', 'Yalıkavak', 'Bitezköy'];
    expect(Adres.filtrele(l, 'bit'), ['Bitez', 'Bitezköy']);
    expect(Adres.filtrele(l, 'ık'), ['Yalıkavak']);
    expect(Adres.filtrele(l, 'IĞ'), isEmpty);
    expect(Adres.filtrele(l, 'gumbet'), ['Gümbet']); // İngilizce klavye
    expect(Adres.filtrele(l, ''), l);
    expect(Adres.filtrele(l, '', sinir: 2).length, 2);
  });

  test('sokaklar il dosyasindan yuklenir, mahalleye gore gelir', () async {
    expect(a.sokakAdlari('Muğla', 'Bodrum', 'Bitez'), isEmpty); // yüklenmeden boş
    await a.sokakYukle('Muğla', okuyucu: (yol) async => File(yol).readAsString());
    final l = a.sokakAdlari('muğla', 'BODRUM', 'Bitez');
    expect(l, isNotEmpty);
    expect(l.every((e) => RegExp(r'(Sokak|Cadde|Bulvar|Meydan|Küme Evler)$').hasMatch(e)), isTrue);
    expect(a.sokakAdlari('Muğla', 'Bodrum', 'Yok Mahalle'), isEmpty);
  });

  testWidgets('OneriAlani yazdıkça öneri gösterir ve seçilince alanı doldurur', (tester) async {
    final c = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: OneriAlani(
              controller: c, label: 'Mahalle', secenekler: () => ['Bitez', 'Gümbet', 'Yalıkavak']),
        ),
      ),
    ));
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    expect(find.text('Gümbet'), findsOneWidget); // dokununca tüm liste açılır
    await tester.enterText(find.byType(TextFormField), 'bi');
    await tester.pumpAndSettle();
    expect(find.text('Bitez'), findsOneWidget);
    expect(find.text('Gümbet'), findsNothing);
    await tester.tap(find.text('Bitez'));
    await tester.pumpAndSettle();
    expect(c.text, 'Bitez');
  });
}
