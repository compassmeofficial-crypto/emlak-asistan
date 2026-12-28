// 3D Türkiye: kare çözülür, bakışa göre kademe seçilir, ekran 20 dilde açılır, gezilir, yakınlaşılır.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const n = UcKare.n;

/// Kuzeyi kara, güneyi deniz olan kareler.
class _Sahte extends UcVeri {
  _Sahte({this.kapali = false});
  bool kapali;
  final kademeler = <int>{};

  @override
  Future<UcKare?> kare(int k, int y, int x) async {
    kademeler.add(k);
    if (kapali) return null;
    final h = (1 << k) / 1200;
    final r = Int16List(n * n), s = Uint8List(n * n), yp = Uint8List(n * n);
    for (var i = 0; i < n * n; i++) {
      final e = (y * n + i ~/ n) * h;
      s[i] = e < 37 ? 255 : 20;
      r[i] = e < 37 ? 0 : 300;
    }
    return UcKare(r, s, yp);
  }

  @override
  Future<List<UcAd>> adlar(double e, double b, {required bool koy}) async =>
      const [UcAd('Ankara', 39.92, 32.85, 0), UcAd('Bodrum', 37.03, 27.43, 2)];
}

void main() {
  test('kare çözülür; eksi yükseklik ve satır farkları doğru', () {
    final p = Uint8List(4 * n * n);
    void fark(int i, int v) {
      p[i] = v & 255;
      p[n * n + i] = (v >> 8) & 255;
    }

    fark(0, -5);
    fark(3, 3005);
    fark(n, 40);
    p[2 * n * n + 7] = 254;
    p[3 * n * n + 7] = 33;
    final k = UcKare.coz(gzip.encode(p));
    expect([k.rakim[0], k.rakim[2], k.rakim[3], k.rakim[n - 1], k.rakim[n]], [-5, -5, 3000, 3000, 40]);
    expect((k.sinif[7], k.yapi[7]), (254, 33));
    final c = k.ceyrek(0, 0);
    expect((c.sinif[14], c.sinif[15], c.sinif[16]), (254, 254, 0));
  });

  test('kademe uzaklıkla artar', () {
    UcBakis b(double o) => UcBakis(39, 35, o, 0, 1);
    expect(b(9).kademe, 0);
    expect(b(4300).kademe, 6);
    var once = 0;
    for (var o = 9.0; o < 5000; o *= 1.1) {
      expect(b(o).kademe, greaterThanOrEqualTo(once));
      once = b(o).kademe;
    }
  });

  test('deniz mavi, kara mavi değil, kenar saydam', () {
    const m = UcAlan.m, g = m * 2;
    final r = Int16List(m * m), s = Uint8List(m * m)..fillRange(0, m * m, 255), y = Uint8List(m * m);
    for (var i = m * (m ~/ 2); i < m * m; i++) {
      s[i] = 10;
      r[i] = 100;
    }
    final p = UcAlan.boya(r, s, y, 0.01, 0.01, false);
    int o(int sat, int sut) => (sat * g + sut) * 4;
    final su = o(m - 150, m), ka = o(m + 150, m);
    expect(p[su + 2], greaterThan(p[su] + 60));
    expect(p[ka + 1], greaterThan(p[ka + 2]));
    expect((p[su + 3], p[ka + 3], p[o(0, 0) + 3]), (255, 255, 0));
  });

  Future<void> bekle(WidgetTester w, bool Function() olana) async {
    for (var i = 0; i < 200 && !olana(); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await w.pump(const Duration(milliseconds: 50));
    }
    expect(olana(), isTrue);
  }

  UcCizer cizer(WidgetTester w) =>
      w.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<UcCizer>().single;
  bool cizildi(WidgetTester w) => w.widgetList<CustomPaint>(find.byType(CustomPaint)).any((c) => c.painter is UcCizer);

  testWidgets('noktaya iner, manzaraya geçer, ülkeye geri çıkar', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    final v = _Sahte();
    await w.pumpWidget(MaterialApp(home: TurkiyeUcEkrani(enlem: 37.03, boylam: 27.43, yer: 'Bodrum', veri: v)));
    await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0);
    await w.tap(find.text(L.t('uc.manzara')));
    await bekle(w, () => cizer(w).a.manzara);
    expect(find.text(L.t('karne.manzara_yuksek')), findsOneWidget);
    final once = cizer(w).b;
    await w.dragFrom(const Offset(180, 400), const Offset(0, 90));
    await w.pump();
    expect(cizer(w).b.enlem, greaterThan(once.enlem));
    for (var i = 0; i < 8; i++) {
      final a = await w.startGesture(const Offset(140, 350)), b = await w.startGesture(const Offset(220, 350));
      await a.moveBy(Offset(-30.0 + 8 * i, 30));
      await b.moveBy(Offset(30, -30.0 - 6 * i));
      await w.pump();
      await a.up();
      await b.up();
    }
    expect(cizer(w).b.yon, isNot(once.yon));
    expect(cizer(w).b.egim, inInclusiveRange(0.36, math.pi / 2));
    await w.tap(find.byIcon(Icons.public_rounded));
    await bekle(w, () => cizer(w).a.kademe == 6 && cizer(w).b.olcek > 4000);
    expect(w.takeException(), isNull);
  });

  testWidgets('20 dilde açılır; bağlantı yoksa yeniden denenir', (w) async {
    w.view.physicalSize = const Size(320, 600);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    addTearDown(() => L.sec('tr'));
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      final v = _Sahte(kapali: d.kod == 'tr');
      await w.pumpWidget(MaterialApp(key: UniqueKey(), home: TurkiyeUcEkrani(veri: v)));
      if (v.kapali) {
        await bekle(w, () => find.text(L.t('cevre.yenile')).evaluate().isNotEmpty);
        v.kapali = false;
        await w.tap(find.text(L.t('cevre.yenile')));
      }
      await bekle(w, () => cizildi(w));
      expect(find.text(L.t('uc.turkiye')), findsOneWidget, reason: d.kod);
      expect(w.takeException(), isNull, reason: d.kod);
    }
  });
}
