// Kayıt formları: yazılamayan kayıt söylenir, dolu form sormadan atılmaz, çift dokunma iki kayıt açmaz,
// talep onaysız silinmez.
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/customers_screen.dart';
import 'package:emlak_asistan/screens/kira_screen.dart';
import 'package:emlak_asistan/screens/plan_screen.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppState s;
  late Musteri mu;
  late Mulk ev;

  Future<void> ac(WidgetTester t, Widget Function() form) async {
    t.view.physicalSize = const Size(1000, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await initializeDateFormatting();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      s = AppState(await Db.open(path: inMemoryDatabasePath));
      await s.load();
      mu = Musteri(ad: 'Örnek');
      await s.saveMusteri(mu);
      ev = Mulk(baslik: 'Daire', fiyat: 5, m2: 5);
      await s.saveMulk(ev);
    });
    await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: s,
      child: MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => Material(child: form()))),
            child: const Text('ac'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('ac'));
    await t.pumpAndSettle();
  }

  Future<void> yazilsin(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
  }

  // (ad, form, Kaydet yazısı, tablo)
  final formlar = <(String, Widget Function(), String, String)>[
    ('müşteri', () => const MusteriFormScreen(), 'customers.kaydet', 'musteri'),
    ('talep', () => TalepFormScreen(musteriId: mu.id!), 'customers.kaydet', 'talep'),
    ('randevu', () => RandevuFormu(gun: DateTime(2027)), 'plan.kaydet', 'randevu'),
    ('kira', () => KiraFormu(mulk: ev), 'portfolio.kaydet', 'kira'),
    ('mülk', () => MulkFormScreen(mulk: ev), 'portfolio.kaydet', 'mulk'),
  ];

  Future<void> doldur(WidgetTester t, String ad) async {
    await t.enterText(find.byType(TextFormField).first, '1234');
    if (ad == 'kira') await t.enterText(find.widgetWithText(TextFormField, L.t('kira.aylik')), '5000');
    await t.pump();
  }

  for (final (ad, form, kaydet, tablo) in formlar) {
    testWidgets('$ad: dolu formda geri tuşu sorar; vazgeçince yazılan durur, onaylayınca çıkar', (t) async {
      await ac(t, form);
      final once = (await t.runAsync(() => s.db.all(tablo)))!;
      await doldur(t, ad);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text(L.t('form.cikilsin_mi')), findsOneWidget);
      await t.tap(find.text(L.t('widgets.vazgec')));
      await t.pumpAndSettle();
      expect(find.text(ad == 'talep' ? '1.234' : '1234'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text(L.t('form.cik')));
      await t.pumpAndSettle();
      expect(find.text('ac'), findsOneWidget);
      expect(await t.runAsync(() => s.db.all(tablo)), once);
    });

    testWidgets('$ad: dokunulmamış form sormadan kapanır', (t) async {
      await ac(t, form);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('ac'), findsOneWidget);
    });

    testWidgets('$ad: yazılamazsa uyarır ve form açık kalır; yer açılınca çift dokunma tek kayıt açar', (t) async {
      await ac(t, form);
      final once = (await t.runAsync(() => s.db.all(tablo)))!.length;
      await doldur(t, ad);
      await t.runAsync(() async {
        for (final o in ['INSERT', 'UPDATE']) {
          await s.db.db.execute("CREATE TRIGGER dolu_$o BEFORE $o ON $tablo BEGIN SELECT RAISE(FAIL,'disk full'); END");
        }
      });
      await t.tap(find.text(L.t(kaydet)));
      await yazilsinKisa(t);
      expect(find.text(L.t('form.kaydedilemedi')), findsOneWidget);
      expect(find.text(ad == 'talep' ? '1.234' : '1234'), findsOneWidget);
      await t.runAsync(() async {
        for (final o in ['INSERT', 'UPDATE']) {
          await s.db.db.execute('DROP TRIGGER dolu_$o');
        }
      });
      await t.tap(find.text(L.t('tel.tamam')));
      await t.pumpAndSettle();
      await t.tap(find.text(L.t(kaydet)));
      await t.tap(find.text(L.t(kaydet)));
      await yazilsin(t);
      expect(await t.runAsync(() => s.db.all(tablo)), hasLength(ad == 'mülk' ? once : once + 1));
      expect(find.text('ac'), findsOneWidget);
    });
  }

  // Tutarlar gerçek formda yazılıp kaydedilir; noktayla da virgülle de aynı sayı saklanmalı.
  for (final dil in ['tr', 'en', 'hi']) {
    for (final (yazilan, beklenen) in const [
      ('25,000', 25000.0), ('25.000', 25000.0), ('1,500,000', 1500000.0), ('1.500.000', 1500000.0),
      ('1250.50', 1250.5), ('1250,50', 1250.5),
    ]) {
      testWidgets('$dil: "$yazilan" mülkte, bütçede ve kirada $beklenen olarak kaydedilir', (t) async {
        await t.runAsync(() => L.sec(dil));
        addTearDown(() => L.sec('tr'));
        for (final (form, alanlar, kaydet, tablo, sutunlar) in [
          (() => MulkFormScreen(mulk: ev), ['portfolio.fiyat', 'portfolio.brut_alan'], 'portfolio.kaydet', 'mulk', ['fiyat', 'm2']),
          (() => TalepFormScreen(musteriId: mu.id!), ['customers.en_yuksek_butce'], 'customers.kaydet', 'talep', ['butce_max']),
          (() => KiraFormu(mulk: ev), ['kira.aylik', 'kira.depozito'], 'portfolio.kaydet', 'kira', ['aylik', 'depozito']),
        ]) {
          await ac(t, form);
          if (tablo == 'kira') await t.enterText(find.byType(TextFormField).first, 'Kiracı');
          for (final a in alanlar) {
            await t.enterText(find.widgetWithText(TextFormField, L.t(a)), yazilan);
          }
          await t.tap(find.text(L.t(kaydet)));
          await yazilsin(t);
          final k = (await t.runAsync(() => s.db.all(tablo)))!.last;
          expect([for (final c in sutunlar) k[c]], [for (final _ in sutunlar) beklenen], reason: tablo);
          await t.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('eski kayıt açılıp tutara dokunmadan kaydedilince değerler değişmez', (t) async {
    addTearDown(() => L.sec('tr'));
    for (final dil in ['tr', 'en', 'fa']) {
      await t.runAsync(() => L.sec(dil));
      for (final (fiyat, m2) in const [(1500000.0, 120.0), (1250.5, 85.5), (999.99, 85.25), (12500000.0, 1500.0)]) {
        await ac(t, () => MulkFormScreen(mulk: ev));
        await t.runAsync(() => s.saveMulk(ev..fiyat = fiyat..m2 = m2));
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await t.tap(find.text('ac'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextFormField).first, 'yeni başlık');
        await t.tap(find.text(L.t('portfolio.kaydet')));
        await yazilsin(t);
        final k = (await t.runAsync(() => s.db.all('mulk')))!.last;
        expect((k['baslik'], k['fiyat'], k['m2']), ('yeni başlık', fiyat, m2), reason: dil);
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('talep silmeden önce sorulur', (t) async {
    await ac(t, () => MusteriDetailScreen(id: mu.id!));
    await t.runAsync(() => s.saveTalep(Talep(musteriId: mu.id!)));
    await t.pumpAndSettle();
    final cop = find.descendant(of: find.byType(ListTile), matching: find.byIcon(Icons.delete_outline)).first;
    await t.tap(cop);
    await t.pumpAndSettle();
    expect(s.talepler, hasLength(1));
    await t.tap(find.text(L.t('widgets.vazgec')));
    await t.pumpAndSettle();
    expect(s.talepler, hasLength(1));
    await t.tap(cop);
    await t.pumpAndSettle();
    await t.tap(find.text(L.t('widgets.sil')));
    await yazilsin(t);
    expect(s.talepler, isEmpty);
  });
}

Future<void> yazilsinKisa(WidgetTester t) async {
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}
