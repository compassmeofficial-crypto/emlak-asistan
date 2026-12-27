import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;

void main() {
  tearDown(() => L.sinamaDosyadan());

  setUpAll(() async {
    final y = FontLoader(Yazi.sans)
      ..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    await y.load();
  });

  testWidgets('portföy satırı dar ekranda hiçbir dilde taşmaz', (t) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final now = DateTime(2026, 12, 27);
    for (final d in kDiller) {
      L.sinamaDosyadan(d.kod);
      await t.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: Yazi.sans),
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: MulkSatiri(
              Mulk(baslik: 'Bodrum arsa', tur: 'arsa', m2: 820, fiyat: 128600000,
                  yetkiBitis: now.add(const Duration(days: 5))),
              key: ValueKey(d.kod), now: now, onTap: () {})),
        ),
      ));
      expect(find.text(L.t('portfolio.yetki_bitiyor')), findsOneWidget, reason: d.kod);
      expect(t.takeException(), isNull, reason: d.kod);
      // Satış/kira rozeti kartın içinde kalır, fiyat görünür.
      expect(t.getRect(find.text(L.t('portfolio.satilik'))).right, lessThanOrEqualTo(325), reason: d.kod);
      expect(t.getSize(find.byType(FittedBox).first).width, greaterThan(40), reason: d.kod);
    }
  });

  test('Rusça alt menü adları dar ekranda tek satıra sığar', () {
    L.sinamaDosyadan('ru');
    for (final k in ['main.bugun', 'main.ajanda', 'main.portfoy', 'main.musteriler', 'main.araclar']) {
      final p = TextPainter(
          text: TextSpan(text: L.t(k), style: const TextStyle(fontFamily: Yazi.sans, fontSize: 11, fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      expect(p.width, lessThanOrEqualTo(72), reason: k);
    }
  });

  test('ajanda ay başlığı Rusçada yalın hâlde', () async {
    await initializeDateFormatting();
    expect(DateFormat('LLLL y', 'ru').format(DateTime(2026, 12)), 'декабрь 2026');
    expect(DateFormat('LLLL y', 'tr').format(DateTime(2026, 12)), 'Aralık 2026');
  });
}
