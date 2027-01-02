import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/masaustu/kurulum/kurulum_sahne.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 47'ye kadar imza, pırıltılar havadayken kesiliyor ve son kare donuk kalıyordu.
  testWidgets('imza çizimi sonuna kadar oynar', (t) async {
    await t.runAsync(() async {
      final c = await ui.instantiateImageCodec(File('assets/kurulum/imza.webp').readAsBytesSync());
      expect(c.frameCount, KurulumSahnesi.imzaKare);
      expect(KurulumSahnesi.auraKare, lessThan(KurulumSahnesi.imzaKare));
      c.dispose();
    });
  });
}
