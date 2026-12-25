// Telefondan çekilen kayıtta görülen kusurlar: peşten gelen uyarı, örtülen düğme, kesilen etiket, "0 B".
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/hizli_islem.dart';
import 'package:emlak_asistan/kesif.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/main.dart';
import 'package:emlak_asistan/screens/ana_kart.dart';
import 'package:emlak_asistan/screens/toplu_mesaj_screen.dart';
import 'package:emlak_asistan/screens/valuation_screen.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:emlak_asistan/yedek.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
      child: MaterialApp(key: UniqueKey(), theme: tasarimTemasi(), home: ekran),
    ));
    await w.pump(const Duration(milliseconds: 500));
  }

  testWidgets('uyarı kendi sekmesinde kalır ve Randevu düğmesini örtmez', (w) async {
    await ac(w, const HomeShell());
    Future<void> sekme(int i) async {
      await w.tap(find.byType(NavigationDestination).at(i));
      for (var k = 0; k < 12; k++) {
        await w.pump(const Duration(milliseconds: 100));
      }
    }

    // Açılıştaki "yedek alınsın mı" sorusu.
    await w.pump(const Duration(seconds: 2));
    if (find.text(L.t('yedekuyari.hayir')).evaluate().isNotEmpty) await w.tap(find.text(L.t('yedekuyari.hayir')));
    await w.pump(const Duration(seconds: 1));
    await sekme(1);
    await w.tap(find.byTooltip(L.t('rota.baslik')).last);
    for (var k = 0; k < 8; k++) {
      await w.pump(const Duration(milliseconds: 100));
    }
    final uyari = find.text(L.t('rota.bos'));
    expect(uyari.hitTestable(), findsOneWidget);
    final kutu = w.getRect(find.ancestor(of: uyari, matching: find.byType(Material)).first);
    final dugme = w.getRect(find.widgetWithText(FloatingActionButton, L.t('plan.randevu')));
    expect(kutu.overlaps(dugme), isFalse);
    await sekme(3);
    expect(uyari.hitTestable(), findsNothing);
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 11));
  });

  testWidgets('şimşek düğmesi keşif kartı dururken çıkmaz, kart gizlenince çıkar', (w) async {
    await ac(w, const HomeShell());
    expect(find.byType(KesifKarti), findsOneWidget);
    expect(find.byType(HizliIslemDugmesi), findsNothing);
    await w.runAsync(() => s.setAyar('kesif_gizli', '1'));
    await w.pump(const Duration(milliseconds: 500));
    expect(find.byType(HizliIslemDugmesi), findsOneWidget);
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 11));
  });

  testWidgets('hızlı değerleme etiketleri kesilmez', (w) async {
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      await ac(w, const ValuationScreen());
      for (final k in ['alan', 'bina_yasi', 'kat', 'toplam_kat']) {
        final e = find.text(L.t('valuation.$k')).evaluate();
        final r = e.first.renderObject! as RenderParagraph;
        expect(r.didExceedMaxLines, isFalse, reason: '${d.kod} $k');
        expect(w.getSize(find.ancestor(of: find.text(L.t('valuation.$k')).first, matching: find.byType(FittedBox)).first).width,
            greaterThan(r.size.width * 0.6), reason: '${d.kod} $k çok küçüldü');
      }
      expect(w.takeException(), isNull);
      final baslik = find.textContaining(L.t('valuation.emsaller_baslik', {'n': 0, 'min': 3}));
      expect(w.getSize(baslik).height, lessThan(60), reason: '${d.kod} başlık bölündü');
    }
  });

  testWidgets('kayıt yokken karşılama yazısı kaymaz; toplu mesajda izin uyarısı görünür', (w) async {
    await ac(w, const HomeShell());
    expect(find.byType(KayanYazi), findsNothing);
    expect(find.text(L.t('ana_kart.hos_geldiniz')), findsOneWidget);
    await ac(w, const TopluMesajScreen());
    await w.scrollUntilVisible(find.text(L.t('toplu.izin')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(L.t('toplu.izin')), findsOneWidget);
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 11));
  });

  test('boş yedekte tahmini boyut 0 B yazmaz', () {
    expect(yedekTahminMetni(0), '< 1 MB');
    expect(yedekTahminMetni(5 * 1024 * 1024), yedekBoyutMetni(5 * 1024 * 1024));
  });
}
