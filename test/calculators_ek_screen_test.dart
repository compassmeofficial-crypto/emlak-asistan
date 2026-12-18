import 'package:emlak_asistan/screens/calculators_screen.dart';
import 'package:emlak_asistan/screens/tools_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('kredi sekmesi: taksit hesaplanır', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CalculatorsScreen(baslangic: 3)));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Kredi tutarı'), '1200000');
    await tester.enterText(find.widgetWithText(TextFormField, 'Aylık faiz oranı'), '0');
    await tester.enterText(find.widgetWithText(TextFormField, 'Vade'), '120');
    await tester.tap(find.text('Hesapla'));
    await tester.pumpAndSettle();
    expect(find.text('Aylık taksit'), findsOneWidget);
    expect(find.textContaining('10.000'), findsWidgets);
  });

  testWidgets('alan çevirici: 2 dönüm = 2000 m²', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CalculatorsScreen(baslangic: 5)));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Alan'), '2');
    await tester.tap(find.text('Çevir'));
    await tester.pumpAndSettle();
    expect(find.text('Metrekare (m²)'), findsWidgets);
    expect(find.text('2000'), findsOneWidget);
  });

  testWidgets('tapu masrafı sekmesi açılır ve hesaplar', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CalculatorsScreen(baslangic: 4)));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Tapuda beyan edilen bedel'), '5000000');
    await tester.tap(find.text('Hesapla'));
    await tester.pumpAndSettle();
    expect(find.text('Alıcı harcı'), findsOneWidget);
    expect(find.textContaining('100.000'), findsWidgets);
  });

  testWidgets('Araçlar ekranında yeni hesaplayıcı kartları görünür', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ToolsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Kredi ve taksit'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tüm hesaplayıcılar'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Tüm hesaplayıcılar'), findsOneWidget);
  });
}
