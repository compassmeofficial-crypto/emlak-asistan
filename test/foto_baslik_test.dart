import 'package:emlak_asistan/foto_baslik.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fotoğraf yüklenemese de başlık, atıf ve yedek gradyan görünür', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: FotoBaslik(
          foto: 'photo-yok',
          fotografci: 'Ada Soyad',
          metin: 'Deneme başlığı',
          simge: Icons.apartment_rounded,
          renk: Color(0xFF0FA38A),
          renk2: Color(0xFF3CD3B0),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Deneme başlığı'), findsOneWidget);
    expect(find.text('Fotoğraf: Ada Soyad / Unsplash'), findsOneWidget);
    expect(find.byIcon(Icons.apartment_rounded), findsOneWidget);
  });
}
