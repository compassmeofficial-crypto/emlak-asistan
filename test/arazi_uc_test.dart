// 3D arazi: komşu kareler doğru yere oturur, önizleme çizilir.
import 'dart:io';
import 'dart:typed_data';

import 'package:emlak_asistan/arazi_uc.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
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

  testWidgets('önizleme kendiliğinden döner, dokununca 3D Türkiye o noktada açılır', (w) async {
    await w.pumpWidget(MaterialApp(
        home: Scaffold(body: ListView(children: [AraziOnizleme(enlem: 37.02, boylam: 27.42, yer: 'Bodrum', hazir: alan)]))));
    await w.pumpAndSettle();
    await w.tap(find.text(L.t('uc.dugme')));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    final e = w.widget<TurkiyeUcEkrani>(find.byType(TurkiyeUcEkrani));
    expect((e.enlem, e.boylam, e.yer), (37.02, 27.42, 'Bodrum'));
  });
}
