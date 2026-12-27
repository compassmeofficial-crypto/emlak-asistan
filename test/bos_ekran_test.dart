// Boş ekran yazıları: kayıt varken "henüz yok", kayıt yokken "filtreye uymuyor" denmez.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/doviz.dart';
import 'package:emlak_asistan/filigran.dart';
import 'package:emlak_asistan/kira.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/customers_screen.dart';
import 'package:emlak_asistan/screens/ana_kart.dart';
import 'package:emlak_asistan/screens/kira_screen.dart';
import 'package:emlak_asistan/screens/piyasa_screen.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:emlak_asistan/screens/toplu_mesaj_screen.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
    kok = await Directory.systemTemp.createTemp('duzeltme_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
    await s.setAyar('yedek_bilgi_goruldu', '1');
  });
  tearDown(() async {
    await L.sec('tr');
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> ac(WidgetTester w, Widget ekran) async {
    w.view.physicalSize = const Size(360, 772);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: s),
        ChangeNotifierProvider<TelIstemci>.value(value: TelIstemci.ornek),
      ],
      child: MaterialApp(key: UniqueKey(), theme: tasarimTemasi(), locale: L.locale,
          supportedLocales: [for (final d in kDiller) Locale(d.kod)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Filigran(child: ekran)),
    ));
    await w.pump(const Duration(milliseconds: 500));
  }

  testWidgets('portföy: kayıt yokken eklemeye çağırır, arama ve süzgeç sonuçsuzsa sonuç yok der', (w) async {
    await ac(w, const PortfolioScreen());
    expect(find.text(L.t('portfolio.henuz_mulk_yok_sag_alttaki')), findsOneWidget);

    await w.runAsync(() => s.saveMulk(Mulk(baslik: 'Deniz manzaralı daire', islem: 'satilik', fiyat: 5000000)));
    await ac(w, const PortfolioScreen());
    await w.enterText(find.byType(TextField).first, 'zzz');
    await w.pump();
    await w.pump();
    expect(find.text(L.t('portfolio.henuz_mulk_yok_sag_alttaki')), findsNothing);
    expect(find.text(L.t('arama.sonuc_yok')), findsOneWidget);

    await w.enterText(find.byType(TextField).first, '');
    await w.pump();
    await w.pump();
    expect(find.text(L.t('arama.sonuc_yok')), findsNothing);
  });

  testWidgets('müşteriler: arama sonuçsuzsa henüz müşteri yok demez', (w) async {
    await ac(w, const CustomersScreen());
    expect(find.text(L.t('customers.henuz_musteri_yok_sag_alttaki')), findsOneWidget);

    await w.runAsync(() => s.saveMusteri(Musteri(ad: 'Deneme Kişi')));
    await ac(w, const CustomersScreen());
    await w.enterText(find.byType(TextField).first, 'zzz');
    await w.pump();
    await w.pump();
    expect(find.text(L.t('customers.henuz_musteri_yok_sag_alttaki')), findsNothing);
    expect(find.text(L.t('arama.sonuc_yok')), findsOneWidget);
  });

  testWidgets('kira: geciken yoksa sözleşme yok demez', (w) async {
    await ac(w, const KiraScreen());
    expect(find.text(L.t('kira.bos')), findsOneWidget);

    final simdi = DateTime.now();
    await w.runAsync(() => s.saveKira(
        Kira(kiraciAd: 'Deneme Kiracı', aylik: 1000, baslangic: simdi, odenenler: {Kira.ayOf(simdi)})));
    await ac(w, const KiraScreen());
    await w.tap(find.text(L.t('kira.geciken_n', {'n': 0})));
    await w.pump();
    expect(find.text(L.t('kira.bos')), findsNothing);
    expect(find.text(L.t('kira.geciken_yok')), findsOneWidget);
  });

  testWidgets('toplu mesaj: hiç müşteri yokken filtreyi suçlamaz', (w) async {
    await ac(w, const TopluMesajScreen());
    await w.scrollUntilVisible(find.text(L.t('toplu.musteri_yok')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(L.t('toplu.kimse_yok')), findsNothing);
    expect(find.text(L.t('toplu.musteri_yok')), findsOneWidget);
  });

  // Sağdan sola dillerde ekleme düğmesi sol alttadır; yazı da solu göstermeli.
  for (final (dil, sag, sol) in [('ar', 'اليمين', 'اليسار'), ('fa', 'راست', 'چپ')]) {
    testWidgets('$dil: boş ekran yazısı düğmenin gerçek yerini söyler', (w) async {
      await w.runAsync(() => L.sec(dil));
      await ac(w, const KiraScreen());
      expect(w.getCenter(find.byType(FloatingActionButton)).dx, lessThan(180));
      for (final k in [
        'portfolio.henuz_mulk_yok_sag_alttaki',
        'customers.henuz_musteri_yok_sag_alttaki',
        'plan.bu_gun_icin_randevu_yok',
        'kira.bos',
      ]) {
        expect(L.t(k), contains(sol), reason: k);
        expect(L.t(k), isNot(contains(sag)), reason: k);
      }
    });
  }

  testWidgets('kurlar: yalnızca telefonda internet yokken internetsiz yazar', (w) async {
    Doviz.kurlar = {};
    addTearDown(() => Doviz.internetYok = false);
    Doviz.internetYok = false;
    await ac(w, const Scaffold(body: PiyasaSekmesi()));
    expect(find.text(L.t('doviz.yukleniyor')), findsWidgets);
    expect(find.textContaining(L.t('doviz.internet_yok')), findsNothing);

    Doviz.internetYok = true;
    Doviz.surum.value++;
    await w.pump();
    expect(find.text('${L.t('doviz.internet_yok')}\n${L.t('doviz.internet_gelince')}'), findsOneWidget);
    await w.pumpWidget(const SizedBox());
  });

  testWidgets('ana kart: internetsiz yazısı 20 dilde taşmaz', (w) async {
    Doviz.kurlar = {};
    Doviz.internetYok = true;
    addTearDown(() => Doviz.internetYok = false);
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await ac(w, const Scaffold(body: KurPaneli()));
      expect(find.text(L.t('doviz.internet_yok')), findsOneWidget, reason: d.kod);
      expect(w.takeException(), isNull, reason: d.kod);
    }
    await w.pumpWidget(const SizedBox());
  });
}
