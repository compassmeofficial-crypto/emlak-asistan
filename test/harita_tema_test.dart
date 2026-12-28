import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/bolge_karnesi.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kfe_yukle.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/screens/map_screen.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _karsitlik(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  tearDown(() => Renk.koyu = false);

  for (final koyu in [false, true]) {
    testWidgets('harita araması okunur (${koyu ? 'karanlık' : 'aydınlık'})', (t) async {
      late AppState s;
      await t.runAsync(() async {
        await L.baslat();
        s = AppState(await Db.open(path: inMemoryDatabasePath));
        await s.load();
        await ilceYukle();
        final b = File('assets/fonts/DejaVuSans.ttf').readAsBytesSync();
        await (FontLoader('DejaVuSans')..addFont(Future.value(ByteData.sublistView(b)))).load();
      });
      Renk.koyu = koyu;
      await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
          value: s,
          child: MaterialApp(theme: tasarimTemasi(koyu: koyu), home: const MapScreen())));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
      await t.pump();
      expect(find.byKey(const ValueKey('harita-kaynak')), findsOneWidget, reason: 'harita kaynağı açıkta durur');
      await t.enterText(find.byType(TextField).first, 'Bodrum');
      await t.pump(const Duration(milliseconds: 300));

      Color kutu(Finder f) =>
          t.widget<Material>(find.ancestor(of: f, matching: find.byType(Material)).first).color!;
      final alan = find.byType(TextField).first;
      final kutuRengi = kutu(alan);
      final yazi = t.state<EditableTextState>(find.descendant(of: alan, matching: find.byType(EditableText)));
      expect(_karsitlik(yazi.widget.style.color!, kutuRengi), greaterThan(4.5), reason: 'yazılan yazı');
      final arama = t.widget<Icon>(find.descendant(of: alan, matching: find.byIcon(Icons.search)));
      expect(_karsitlik(arama.color!, kutuRengi), greaterThan(4.5), reason: 'büyüteç');

      final sonuc = find.byType(ListTile).first;
      expect(sonuc, findsOneWidget);
      final baslik = t.widget<RichText>(find.descendant(of: sonuc, matching: find.byType(RichText)).at(1));
      expect(_karsitlik(baslik.text.style!.color!, kutu(sonuc)), greaterThan(4.5), reason: 'arama sonucu');

      await t.tap(sonuc);
      await t.pump(const Duration(seconds: 1));
      // Haritaya dokunulunca ilçe etiketi çıkar.
      final harita = t.widget<FlutterMap>(find.byType(FlutterMap));
      harita.options.onTap!(const TapPosition(Offset.zero, Offset.zero), const LatLng(37.0344, 27.4305));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump();
      // 3D yalnızca arsa seçiliyken çıkar.
      final uc = find.byKey(const ValueKey('harita-3d'));
      bool karnede() => t.widget<KarneKarti>(find.byType(KarneKarti)).ucBoyut;
      for (final (tur, var_) in [('daire', false), ('arsa', true), ('isyeri', false)]) {
        await t.tap(find.text(L.t('map.$tur')).first);
        await t.pump();
        expect(uc, var_ ? findsOneWidget : findsNothing, reason: tur);
        expect(karnede(), var_, reason: tur);
      }
      final etiket = find.byIcon(Icons.place);
      expect(etiket, findsWidgets);
      expect(_karsitlik(t.widget<Icon>(etiket.first).color!, kutu(etiket.first)), greaterThan(4.5),
          reason: 'konum etiketi');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }
}
