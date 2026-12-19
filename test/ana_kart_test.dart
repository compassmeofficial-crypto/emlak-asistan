import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/ana_kart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('saat her saniye ilerler, tarih ve sıradaki randevu görünür', (tester) async {
    var t = DateTime(2026, 12, 18, 21, 29, 47);
    final r = Randevu(
        tur: 'gosterim',
        baslik: 'Kadıköy gösterimi',
        baslangic: DateTime(2026, 12, 19, 11, 0));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AnaKart(
            ad: 'Ayşe',
            selam: 'İyi akşamlar',
            siradaki: r,
            siradakiMusteri: 'Ali Yılmaz',
            simdi: () => t,
          ),
        ),
      ),
    ));
    expect(find.text('21:29'), findsOneWidget);
    expect(find.text(':47'), findsOneWidget);
    expect(find.text('Ayşe'), findsOneWidget);
    expect(find.text('Cuma, 18 Aralık 2026'), findsOneWidget);
    expect(find.textContaining('Yarın 11:00 · Kadıköy gösterimi · Ali Yılmaz'), findsOneWidget);

    t = DateTime(2026, 12, 18, 21, 29, 48);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(':48'), findsOneWidget);

    t = DateTime(2026, 12, 18, 21, 30, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('21:30'), findsOneWidget);
    expect(find.text(':00'), findsOneWidget);

    // Zamanlayıcı ekran kapanınca iptal edilmeli (bekleyen timer kalmamalı).
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('randevu yoksa bilgi satırı gösterilir', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: AnaKart(ad: '', selam: 'Günaydın'))),
    ));
    expect(find.text('Hoş geldiniz'), findsOneWidget);
    expect(find.text('Planlanmış randevu yok'), findsOneWidget);
    expect(find.byKey(const ValueKey('ana-kart-emblem')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('emblem profil düğmesiyle çakışmaz (gündüz ve gece)', (tester) async {
    for (final saat in [13, 2]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnaKart(
              ad: 'Ayşe',
              selam: 'Merhaba',
              onProfil: () {},
              simdi: () => DateTime(2026, 12, 19, saat, 0, 0),
            ),
          ),
        ),
      ));
      final profil = tester.getRect(find.byTooltip('Profil'));
      final emblem = tester.getRect(find.byKey(const ValueKey('ana-kart-emblem')));
      expect(profil.overlaps(emblem), isFalse, reason: 'saat=$saat profil=$profil emblem=$emblem');
      await tester.pump(const Duration(seconds: 2)); // parıltı animasyonu hata vermeden oynar
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
