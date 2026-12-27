// Sağdan sola dillerde harfler döner, telefon numarası dönmez.
import 'package:emlak_asistan/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Metnin ekranda soldan sağa görünen hâli.
String gorunen(String m) {
  final tp = TextPainter(
      text: TextSpan(text: m, style: const TextStyle(fontSize: 20)), textDirection: L.yon)
    ..layout();
  final l = <(double, String)>[];
  for (var i = 0; i < m.length; i++) {
    if (m[i] == '\u2066' || m[i] == '\u2069') continue;
    final b = tp.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1));
    l.add((b.first.left, m[i]));
  }
  l.sort((a, b) => a.$1.compareTo(b.$1));
  return l.map((e) => e.$2).join();
}

void main() {
  tearDown(() => L.sinamaDosyadan());
  for (final dil in ['ar', 'fa', 'tr']) {
    testWidgets('$dil: numara yazıldığı sırayla görünür', (t) async {
      L.sinamaDosyadan(dil);
      for (final n in ['0532 111 22 33', '+90 532 111 22 33', '0 (532) 111 22 33', '05321112233']) {
        expect(gorunen(L.numara(n)), n);
      }
      if (dil == 'ar') expect(gorunen('0532 111 22 33'), '33 22 111 0532'); // kilitsiz hâli ters
      expect(L.numara(''), '');
      // Arapça ad yanında da numara bozulmaz, ad kendi yönünde döner.
      if (dil == 'ar') {
        expect(gorunen(L.numara('أحمد · 0532 111 22 33')), '0532 111 22 33 · دمحأ');
      }
      if (dil == 'tr') expect(L.numara('Ali · 0532 111 22 33'), 'Ali · 0532 111 22 33');
    });
  }
}
