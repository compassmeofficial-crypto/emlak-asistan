// Yan tutulan telefon: hiçbir ekran taşmaz, menü solda durur, çevirince açık sayfa ve yazılan yazı kaybolmaz.
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kartvizit.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/main.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/calculators_screen.dart';
import 'package:emlak_asistan/screens/customers_screen.dart';
import 'package:emlak_asistan/screens/gelir_screen.dart';
import 'package:emlak_asistan/screens/kentsel_donusum_screen.dart';
import 'package:emlak_asistan/screens/kfe_screen.dart';
import 'package:emlak_asistan/screens/kira_screen.dart';
import 'package:emlak_asistan/screens/map_screen.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:emlak_asistan/screens/profile_screen.dart';
import 'package:emlak_asistan/screens/today_screen.dart';
import 'package:emlak_asistan/screens/toplu_mesaj_screen.dart';
import 'package:emlak_asistan/screens/valuation_screen.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:emlak_asistan/yatay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const yan = Size(832, 384), dik = Size(384, 832);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState s;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting();
    for (final (ad, dosyalar) in [
      (Yazi.sans, ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']),
      (Yazi.serif, ['DejaVuSerif.ttf', 'DejaVuSerif-Bold.ttf']),
    ]) {
      final y = FontLoader(ad);
      for (final d in dosyalar) {
        y.addFont(rootBundle.load('assets/fonts/$d'));
      }
      await y.load();
    }
    if (Platform.environment['IC'] case final yol?) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(yol).readAsBytesSync())))).load();
    }
    kok = await Directory.systemTemp.createTemp('yatay_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
    await s.setAyar('yedek_bilgi_goruldu', '1');
    await s.saveMulk(Mulk(
        baslik: 'Örnek deniz manzaralı arsa', tur: 'arsa', il: 'Muğla', ilce: 'Bodrum', m2: 820, fiyat: 18500000, enlem: 37.05, boylam: 27.4));
  });
  tearDown(() async {
    await L.sec('tr');
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> ac(WidgetTester w, Widget ekran, {Size boy = yan}) async {
    w.view.physicalSize = boy;
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<TelIstemci>.value(value: TelIstemci.ornek),
      ],
      child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: tasarimTemasi(),
          builder: (c, child) => KeyedSubtree(key: const ValueKey('cek'), child: RepaintBoundary(child: ekranCercevesi(c, child))),
          home: ekran),
    ));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
  }

  // Veritabanı işleri ve sayaçlar bitsin.
  Future<void> kapat(WidgetTester w) async {
    await w.pumpWidget(const SizedBox());
    for (var i = 0; i < 5; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await w.pump(const Duration(seconds: 11));
    }
  }

  // YATAY_CIKTI verilirse resim de kaydedilir.
  Future<void> cek(WidgetTester w, String ad) async {
    final yol = Platform.environment['YATAY_CIKTI'];
    if (yol == null) return;
    await w.runAsync(() async {
      final r = w.renderObject<RenderRepaintBoundary>(find.descendant(of: find.byKey(const ValueKey('cek')), matching: find.byType(RepaintBoundary)).first);
      final i = await r.toImage(pixelRatio: 2);
      File('$yol/$ad.png').writeAsBytesSync((await i.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  final ekranlar = <String, Widget Function()>{
    'harita': () => const MapScreen(),
    'mulk_formu': () => const MulkFormScreen(),
    'mulk': () => MulkDetailScreen(id: s.mulkler.first.id!),
    'profil': () => const ProfileScreen(),
    'degerleme': () => const ValuationScreen(),
    'hesap': () => const CalculatorsScreen(),
    'gelir': () => const GelirScreen(),
    'kira': () => const KiraScreen(),
    'mesaj': () => const TopluMesajScreen(),
    'kentsel': () => const KentselDonusumScreen(),
    'musteri_formu': () => const MusteriFormScreen(),
    'endeks': () => const KfeScreen(),
    'kartvizit': () => const KartvizitEkrani(),
  };

  for (final dil in ['tr', 'de', 'ru', 'ar']) {
    testWidgets('yan ekranda taşma yok: $dil', (w) async {
      await w.runAsync(() => L.sec(dil));
      await ac(w, const HomeShell());
      for (var i = 0; i < 5; i++) {
        final ad = L.t(['main.bugun', 'main.ajanda', 'main.portfoy', 'main.musteriler', 'main.araclar'][i]);
        final menu = find.ancestor(of: find.text(ad), matching: find.byWidgetPredicate((x) => x is InkWell && x.child is Column));
        await w.tap(menu.last);
        await w.pump();
        await w.pump(const Duration(seconds: 1));
        await w.pump(const Duration(seconds: 2));
        expect(w.takeException(), isNull, reason: '$dil $ad');
        await cek(w, '$dil-$i');
      }
      expect(find.byType(NavigationBar), findsNothing);
      for (final e in ekranlar.entries) {
        await ac(w, e.value());
        expect(w.takeException(), isNull, reason: '$dil ${e.key}');
        await cek(w, '$dil-${e.key}');
      }
      await kapat(w);
    });
  }

  testWidgets('çevirince sekme, açık sayfa ve yazılan yazı kalır; dik ekran değişmez', (w) async {
    await ac(w, const HomeShell(), boy: dik);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(w.getSize(find.byType(HomeShell)), dik);
    await w.tap(find.text(L.t('main.portfoy')).last);
    await w.pump(const Duration(seconds: 1));
    Navigator.push(w.element(find.byType(HomeShell)), MaterialPageRoute<void>(builder: (_) => const MapScreen()));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    await w.enterText(find.byKey(const ValueKey('enlem')), '37.05');
    w.view.physicalSize = yan;
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    expect(w.widget<TextField>(find.byKey(const ValueKey('enlem'))).controller!.text, '37.05');
    await w.pump(const Duration(seconds: 1)); // parçalar yerine otursun
    // Harita solda, bilgiler sağda
    expect(w.getCenter(find.byKey(const ValueKey('enlem'))).dx, greaterThan(yan.width / 2));
    Navigator.pop(w.element(find.byType(MapScreen)));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Örnek deniz manzaralı arsa'), findsWidgets);
    w.view.physicalSize = dik;
    await w.pump(const Duration(seconds: 1));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(w.takeException(), isNull);
    await kapat(w);
  });

  testWidgets('çevirince parçalar eski yerinden kalkar, yerine yerleşir, şölen biter', (w) async {
    await ac(w, const HomeShell(), boy: dik);
    await w.pump(const Duration(seconds: 5));
    final kart = find.byWidgetPredicate((x) => x is YerineKay && x.ad == 'bugun-pro');
    Offset yer() => w.getTopLeft(find.descendant(of: kart, matching: find.byType(ProSeridi)));
    w.view.physicalSize = yan;
    await w.pump();
    await w.pump();
    await w.pump(const Duration(milliseconds: 120));
    final yolda = yer();
    expect(find.byWidgetPredicate((x) => x is CustomPaint && x.painter is SolenCizer), findsOneWidget);
    await w.pump(const Duration(seconds: 2));
    expect((yer() - yolda).distance, greaterThan(40));
    expect(yer().dx, greaterThan(yan.width / 2));
    expect(find.byWidgetPredicate((x) => x is CustomPaint && x.painter is SolenCizer), findsNothing);
    expect(w.takeException(), isNull);
    await kapat(w);
  });

  testWidgets('üst üste ve uçuşun ortasında çevirince parça kaybolmaz, hata çıkmaz', (w) async {
    await ac(w, const HomeShell(), boy: dik);
    Navigator.push(w.element(find.byType(HomeShell)), MaterialPageRoute<void>(builder: (_) => const MapScreen()));
    await w.pump();
    await w.pump(const Duration(seconds: 1));
    for (final ms in [2000, 2000, 300, 40, 300, 2000]) {
      w.view.physicalSize = w.view.physicalSize == dik ? yan : dik;
      await w.pump();
      await w.pump();
      await w.pump(Duration(milliseconds: ms));
      expect(w.takeException(), isNull);
    }
    await w.pump(const Duration(seconds: 2));
    void gorunur() {
      final parca = find.byType(YerineKay);
      expect(parca, findsWidgets);
      for (final e in parca.evaluate()) {
        final o = find.descendant(of: find.byWidget(e.widget), matching: find.byType(Opacity)).first;
        expect(w.widget<Opacity>(o).opacity, 1, reason: (e.widget as YerineKay).ad);
      }
    }

    gorunur();
    Navigator.pop(w.element(find.byType(MapScreen)));
    await w.pump();
    await w.pump(const Duration(seconds: 2));
    gorunur();
    w.view.physicalSize = yan;
    await w.pump();
    await w.pump();
    await w.pump(const Duration(seconds: 2));
    gorunur();
    expect(w.takeException(), isNull);
    await kapat(w);
  });

  testWidgets('tablet yan tutulunca telefon sayılmaz', (w) async {
    late bool y;
    await ac(w, Builder(builder: (c) {
      y = yatayTelefon(c);
      return const SizedBox();
    }), boy: const Size(1280, 800));
    expect(y, isFalse);
  });
}
