import 'package:emlak_asistan/masaustu/tel/eslesme_gosterisi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
void main() {
  testWidgets('kutlama kapanırken dokunulursa alttaki sayfa kapanmaz', (t) async {
    late BuildContext ic;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (d) { ic = d; return const Scaffold(body: Text('ESLESTIR SAYFASI')); })), child: const Text('ac'))))));
    await t.tap(find.text('ac')); await t.pumpAndSettle();
    eslesmeKutlamasi(ic, ad: 'Raina');
    await t.pump(); await t.pump(const Duration(milliseconds: 4250));
    await t.tapAt(const Offset(20, 20)); await t.pump();
    await t.pump(const Duration(milliseconds: 160)); await t.pump(const Duration(seconds: 1)); await t.pump(const Duration(seconds: 1));
    expect(find.text('ESLESTIR SAYFASI'), findsOneWidget);
    expect(find.byType(EslesmeGosterisi), findsNothing);
  });
}
