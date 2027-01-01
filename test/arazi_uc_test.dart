// 3D arazi: komşu kareler doğru yere oturur, bütün bakış yönlerinde ve 20 dilde sorunsuz çizilir.
import 'dart:typed_data';

import 'package:emlak_asistan/arazi_uc.dart';
import 'package:emlak_asistan/kat_bolgesi.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Batısı deniz, ortasında göl olan düz arazi.
class _Sahte extends UcVeri {
  bool kopuk = false;

  @override
  Future<UcKare?> kare(int k, int y, int x) async {
    if (kopuk && x.isEven) return null;
    const n = UcKare.n;
    final r = Int16List(n * n), s = Uint8List(n * n);
    for (var i = 0; i < n * n; i++) {
      final b = x * n + i % n, e = y * n + i ~/ n;
      final deniz = b < 32884;
      s[i] = deniz ? 255 : (b - 32904).abs() < 6 && (e - 44424).abs() < 6 ? 253 : 30;
      r[i] = deniz ? 0 : 400;
    }
    return UcKare(r, s, Uint8List(n * n));
  }

  @override
  Future<Uint8List?> manzaraKare(int k, int y, int x) async => kopuk ? null : Uint8List(0);

  @override
  Future<Uint8List?> ham(String yol) async => null;
  @override
  Future<List<UcAd>> adlar(UcBakis b) async =>
      const [UcAd('Örnekköy', 37.03, 27.43, 4), UcAd('Uzakköy', 38, 28, 4), UcAd('Örnek Gölü', 37.02, 27.42, 5, tur: 'gol', esik: 90)];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Sahte saatin dışında bir kez okunur; sonra her ekran hazır bulur.
  setUpAll(KatBolgesi.yukle);

  TestWidgetsFlutterBinding.ensureInitialized();
  final veri = _Sahte();
  late AraziAlani alan;
  setUpAll(() async => alan = (await AraziAlani.getir(37.02, 27.42, veri: veri))!);

  test('deniz ve göl su sayılır; alan dışındaki ad alınmaz; eksik kare varsa çizilmez', () async {
    const n = AraziAlani.n;
    expect(alan.su(n * (n ~/ 2) + n ~/ 2), isTrue, reason: 'göl');
    expect(alan.su(n * (n ~/ 2)), isTrue, reason: 'deniz');
    expect(alan.su(n * 5 + n - 5), isFalse);
    expect([for (final y in alan.adlar) y.ad], ['Örnekköy', 'Örnek Gölü']);
    expect(await AraziAlani.getir(38.52, 30.1, veri: _Sahte()..kopuk = true), isNull);
  });

  test('alanın ölçüleri', () async {
    expect(alan.enKm, closeTo(8.89, 0.02));
    expect(alan.boyKm, closeTo(11.06, 0.01));
    await L.sec('tr');
    final e = EksenYazilari(alan);
    expect(e.x, 'Doğu-Batı 8,9 km');
    expect(e.y, 'Kuzey-Güney 11,1 km');
    expect(e.ozet, '8,9 × 11,1 km  ·  98 km²');
    expect(e.rakim, 'Rakım 0 – 400 m');
  });

  // Resim ayrı iş parçacığında boyanır; gelene kadar beklenir.
  Future<void> bekle(WidgetTester w, Finder f) async {
    for (var i = 0; i < 300 && f.evaluate().isEmpty; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await w.pump(const Duration(milliseconds: 20));
    }
    expect(f, findsWidgets);
  }

  final maket = find.byWidgetPredicate((x) => x is CustomPaint && x.painter is AraziCizer);

  testWidgets('20 dilde açılır, çevrilir, manzaraya geçilir', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    addTearDown(() => L.sec('tr'));
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await w.pumpWidget(MaterialApp(
          key: UniqueKey(), home: AraziUcEkrani(enlem: 36.72, boylam: 27.68, yer: 'Örnek Mahallesi, Datça, Muğla', hazir: alan, veri: veri)));
      await bekle(w, maket);
      await w.pumpAndSettle();
      // Alçak yer: 5. kat kendiliğinden çıkmaz, dokununca açılır.
      expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), findsNothing);
      await w.ensureVisible(find.text(L.t('karne.daha_kat')));
      await w.pumpAndSettle();
      await w.tap(find.text(L.t('karne.daha_kat')));
      await w.pump();
      expect(find.text(L.t('karne.daha_kat')), findsNothing);
      expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), findsOneWidget);
      await w.pump();
      expect(find.text(L.t('karne.manzara_yuksek')), findsOneWidget, reason: d.kod);
      expect(w.takeException(), isNull, reason: d.kod);
    }
    for (var i = 0; i < 9; i++) {
      await w.dragFrom(const Offset(180, 350), Offset(90, i.isEven ? 60 : -80));
      await w.pump();
    }
    expect(w.takeException(), isNull);
  });

  testWidgets("Bodrum'da 5. kat hiç çıkmaz; yüksek binalı yerde kendiliğinden çıkar", (w) async {
    for (final (e, b, bodrum) in [(37.1046, 27.2925, true), (40.98, 29.06, false)]) {
      await w.pumpWidget(MaterialApp(key: UniqueKey(), home: AraziUcEkrani(enlem: e, boylam: b, yer: 'X', hazir: alan, veri: veri)));
      await bekle(w, maket);
      await w.pumpAndSettle();
      expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(2)})), findsOneWidget);
      expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), bodrum ? findsNothing : findsOneWidget);
      expect(find.text(L.t('karne.daha_kat')), findsNothing);
    }
  });

  testWidgets('önizleme kendiliğinden döner, dokununca tam ekran açılır', (w) async {
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(children: [AraziOnizleme(enlem: 37.02, boylam: 27.42, yer: 'Bodrum', manzaraVar: false, hazir: alan, veri: veri)]))));
    await bekle(w, maket);
    await w.pumpAndSettle();
    await w.tap(find.text(L.t('uc.dugme')));
    await w.pump();
    await bekle(w, find.descendant(of: find.byType(AraziUcEkrani), matching: maket));
    expect(find.byType(AraziUcEkrani), findsOneWidget);
    expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(2)})), findsNothing);
  });
}
