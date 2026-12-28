// Dijital kartvizit: rehber kaydı doğru, 20 dilde yazılı, ekran taşmaz, eksik profilde kart çıkmaz.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kartvizit.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState s;
  final cikti = Platform.environment['KART_CIKTI'];

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final y = FontLoader(Yazi.sans);
    for (final d in ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']) {
      y.addFont(rootBundle.load('assets/fonts/$d'));
    }
    await y.load();
    if (Platform.environment['IC'] case final yol?) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(yol).readAsBytesSync())))).load();
    }
    kok = await Directory.systemTemp.createTemp('kart_');
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
  });
  tearDown(() async {
    await L.sec('tr');
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> doldur() async {
    await s.setAyar('ad', 'Örnek Danışman');
    await s.setAyar('ofis', 'Örnek Gayrimenkul');
    await s.setAyar('telefon', '0532 000 00 00');
    await s.setAyar('yetki_no', '4800000');
  }

  Future<void> ac(WidgetTester w, {Size boy = const Size(384, 832)}) async {
    w.view.physicalSize = boy;
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: s,
      child: RepaintBoundary(
        key: const ValueKey('kok'),
        child: MaterialApp(
          theme: tasarimTemasi(),
          builder: (_, c) => Directionality(textDirection: L.yon, child: c!),
          home: const KartvizitEkrani(),
        ),
      ),
    ));
    for (var i = 0; i < 4; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await w.pump(const Duration(milliseconds: 300));
    }
  }

  test('rehber kaydı: ad soyad ayrılır, numara ülke koduyla yazılır, özel işaretler kaçırılır', () {
    const k = Kartvizit(ad: 'Ayşe Nur  Örnek', ofis: 'Deniz, Kara; Emlak', telefon: '0532 000 00 00', yetkiNo: '1');
    expect(k.vcard, contains('\r\nN:Örnek;Ayşe Nur;;;\r\n'));
    expect(k.vcard, contains('\r\nORG:Deniz\\, Kara\\; Emlak\r\n'));
    expect(k.vcard, contains('\r\nTEL;TYPE=CELL:+905320000000\r\n'));
    expect(k.vcard, isNot(contains('NOTE')));
    const t = Kartvizit(ad: 'Ayşe', ofis: '', telefon: '');
    expect(t.vcard, contains('\r\nN:;Ayşe;;;\r\n'));
    expect(t.vcard, isNot(contains('ORG')));
    expect(t.vcard, isNot(contains('TEL')));
  });

  test('uygulamanın her dilinde kart yazısı var', () {
    expect(Kartvizit.diller.toSet(), {for (final d in kDiller) d.kod});
  });

  testWidgets('müşteriye giden görsel her görünümde ve uzun adla oluşur', (w) async {
    await w.runAsync(() async {
      for (final (i, k) in [
        const Kartvizit(ad: 'Örnek Danışman', ofis: 'Örnek Gayrimenkul', telefon: '0532 000 00 00', yetkiNo: '4800000'),
        const Kartvizit(ad: 'Örnek Danışman', ofis: 'Örnek Gayrimenkul', telefon: '0532 000 00 00', dil: 'ru', gorunum: KartGorunum.beyaz),
        const Kartvizit(ad: 'Örnek Danışman', ofis: 'Örnek Gayrimenkul', telefon: '0532 000 00 00', yetkiNo: '4800000', dil: 'ar', gorunum: KartGorunum.altin),
        const Kartvizit(
            ad: 'Abdurrahman Muhammed Karamustafaoğulları',
            ofis: 'Uluslararası Gayrimenkul Yatırım ve Danışmanlık Hizmetleri Limited Şirketi',
            telefon: '+90 532 000 00 00',
            yetkiNo: '4800000',
            dil: 'de',
            pro: true),
      ].indexed) {
        final b = await k.olustur();
        final r = (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;
        expect((r.width, r.height), (1080, 1350));
        if (cikti != null) File('$cikti/gorsel$i.png').writeAsBytesSync(b);
      }
    });
  });

  testWidgets('profil boşsa kart yerine açıklama çıkar', (w) async {
    await ac(w);
    expect(find.text(L.t('kartvizit.eksik')), findsOneWidget);
    expect(find.text(L.t('kartvizit.paylas')), findsNothing);
  });

  testWidgets('görünüm ve yetki no seçimi kaydedilir, karekod tam ekran açılır', (w) async {
    await w.runAsync(doldur);
    await ac(w);
    Future<void> cek(String ad) async {
      if (cikti == null) return;
      final r = w.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('kok')));
      await w.runAsync(() async {
        final b = await (await r.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
        File('$cikti/$ad.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    await cek('ekran');
    Future<void> dokun(Finder f) async {
      await w.ensureVisible(f);
      await w.tap(f);
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await w.pump(const Duration(milliseconds: 400));
    }

    await dokun(find.text(L.t('kartvizit.altin')));
    expect(s.ayar['kart_gorunum'], 'altin');
    await dokun(find.byType(Switch));
    expect(s.ayar['kart_yetki'], '0');
    await dokun(find.text(L.t('kartvizit.karekod')));
    await w.pump(const Duration(seconds: 1));
    expect(find.text('Karekodu okutun, beni rehberinize ekleyin'), findsOneWidget);
    await cek('karekod');
    expect(w.takeException(), isNull);
  });

  for (final d in kDiller) {
    testWidgets('taşma yok: ${d.kod}', (w) async {
      await w.runAsync(() async {
        await doldur();
        await L.sec(d.kod);
      });
      await ac(w, boy: const Size(340, 640));
      expect(w.takeException(), isNull);
      await w.drag(find.byType(ListView), const Offset(0, -500));
      await w.pump();
      expect(find.text(L.t('kartvizit.karekod')), findsOneWidget);
      expect(w.takeException(), isNull);
    });
  }
}
