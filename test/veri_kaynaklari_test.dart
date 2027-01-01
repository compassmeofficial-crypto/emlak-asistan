import 'package:emlak_asistan/screens/veri_kaynaklari.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('veri kaynakları penceresi atıfları gösterir', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => veriKaynaklariGoster(context),
          child: const Text('aç'),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.text('Veri kaynakları ve atıflar'), findsOneWidget);
    expect(find.textContaining('Overture Maps Foundation'), findsNWidgets(2)); // ilçe sınırları ve çevre verisi
    expect(find.textContaining('OpenStreetMap'), findsWidgets);
    expect(find.textContaining('TCMB EVDS'), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Veri kaynakları ve atıflar'), findsNothing);
  });
}
