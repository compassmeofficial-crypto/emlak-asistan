import 'dart:ui' as ui;

import 'package:emlak_asistan/screens/gokyuzu.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Saat dilimi bağımsız olsun diye anlar UTC verilir (Türkiye saati = UTC+3).
  test('aralık gününde doğuş ve batış makul', () {
    final (dog, bat) = GunesZamani.hesapla(DateTime.utc(2026, 12, 18, 12));
    final dogDk = dog.toUtc().hour * 60 + dog.toUtc().minute;
    final batDk = bat.toUtc().hour * 60 + bat.toUtc().minute;
    expect(dogDk, inInclusiveRange(4 * 60 + 40, 5 * 60 + 10)); // ~07:53 TR
    expect(batDk, inInclusiveRange(14 * 60 + 5, 14 * 60 + 35)); // ~17:19 TR
  });

  test('haziranda gün uzun, aralıkta kısa', () {
    final (d1, b1) = GunesZamani.hesapla(DateTime.utc(2026, 6, 21, 12));
    final (d2, b2) = GunesZamani.hesapla(DateTime.utc(2026, 12, 21, 12));
    expect(b1.difference(d1).inMinutes, greaterThan(14 * 60));
    expect(b2.difference(d2).inMinutes, lessThan(10 * 60));
  });

  test('faz: öğlen 1, gece yarısı 0, doğuş ve batışta ortada', () {
    expect(GunesZamani.faz(DateTime.utc(2026, 12, 18, 9)), 1.0); // 12:00 TR
    expect(GunesZamani.faz(DateTime.utc(2026, 12, 18, 21)), 0.0); // 00:00 TR
    expect(GunesZamani.faz(DateTime.utc(2026, 12, 18, 2)), 0.0); // 05:00 TR
    final (dog, bat) = GunesZamani.hesapla(DateTime.utc(2026, 12, 18, 12));
    expect(GunesZamani.faz(dog), closeTo(0.5, 0.05));
    expect(GunesZamani.faz(bat), closeTo(0.5, 0.05));
    expect(GunesZamani.faz(dog.add(const Duration(minutes: 40))), 1.0);
  });

  test('gökyüzü her fazda çökmeden çizilir', () {
    for (final f in [0.0, 0.3, 0.5, 0.8, 1.0]) {
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec);
      GokyuzuPainter(faz: f, zaman: const AlwaysStoppedAnimation(0.4))
          .paint(c, const ui.Size(360, 230));
      rec.endRecording();
    }
  });
}
