// 3D arazi: komşu kareler doğru yere oturur, bütün bakış yönlerinde ve 20 dilde sorunsuz çizilir.
import 'dart:io';
import 'dart:typed_data';

import 'package:emlak_asistan/arazi_uc.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Her hücresi aynı yükseklikte kare.
List<int> kare(int metre, {int gorus = 10}) {
  final p = Uint8List(6 * 3600);
  for (var s = 0; s < 60; s++) {
    p[s * 60] = metre & 255;
    p[3600 + s * 60] = metre >> 8;
  }
  p.fillRange(3 * 3600, 4 * 3600, gorus);
  p.fillRange(5 * 3600, 6 * 3600, 30);
  return gzip.encode(p);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const n = AraziAlani.n;
  // Alan (740, 548) karesinin ortasını merkez alır; batıdaki kare yok, yani açık deniz.
  final alan = AraziAlani.birlestir({
    (740, 548): kare(100),
    (741, 548): kare(400, gorus: 0),
    (740, 549): kare(250, gorus: 30),
  }, 740 * 60 + 30 - n ~/ 2, 548 * 60 + 30 - n ~/ 2, 37.02);

  test('kareler yerine oturur, olmayan kare denizdir', () {
    int i(int s, int x) => (n ~/ 2 + s) * n + n ~/ 2 + x;
    expect(alan.rakim[i(0, 0)], 100);
    expect(alan.rakim[i(29, 29)], 100);
    expect(alan.rakim[i(30, 0)], 400);
    expect(alan.rakim[i(0, 30)], 250);
    expect(alan.deniz(i(0, -31)), isTrue);
    expect(alan.rakim[i(0, -31)], 0);
    expect(alan.deniz(i(0, -30)), isFalse);
    final renk = araziRenkleri(alan, manzara: true);
    expect(renk.length, n * n);
    expect(renk.every((c) => (c >> 24) & 255 == 255), isTrue);
    expect(renk[i(40, 0)], isNot(renk[i(0, 40)]));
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

  testWidgets('20 dilde açılır, çevrilir, manzaraya geçilir', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    addTearDown(() => L.sec('tr'));
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await w.pumpWidget(MaterialApp(
          key: UniqueKey(), home: AraziUcEkrani(enlem: 37.02, boylam: 27.42, yer: 'Örnek Mahallesi, Bodrum, Muğla', hazir: alan)));
      await w.pumpAndSettle();
      await w.tap(find.text(L.t('uc.manzara')));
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

  testWidgets('önizleme kendiliğinden döner, dokununca tam ekran açılır', (w) async {
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(children: [AraziOnizleme(enlem: 37.02, boylam: 27.42, yer: 'Bodrum', manzaraVar: false, hazir: alan)]))));
    await w.pumpAndSettle();
    await w.tap(find.text(L.t('uc.dugme')));
    await w.pumpAndSettle();
    expect(find.byType(AraziUcEkrani), findsOneWidget);
    expect(find.text(L.t('uc.manzara')), findsNothing);
  });
}
