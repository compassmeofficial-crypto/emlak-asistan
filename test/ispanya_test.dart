import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/adres.dart';
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/arac_kaydi.dart';
import 'package:emlak_asistan/birimfiyat.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/doviz.dart';
import 'package:emlak_asistan/emsal_bank.dart';
import 'package:emlak_asistan/ilce_bul.dart';
import 'package:emlak_asistan/kfe_yukle.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/calculators_screen.dart';
import 'package:emlak_asistan/screens/kfe_screen.dart';
import 'package:emlak_asistan/screens/map_screen.dart';
import 'package:emlak_asistan/screens/piyasa_screen.dart';
import 'package:emlak_asistan/suc.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:emlak_asistan/tufe.dart';
import 'package:emlak_asistan/ulke.dart';
import 'package:emlak_asistan/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

class _BosDb implements Db {
  @override
  Future<void> writeSetting(String key, String value) async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

IlceVeri _sinir() => IlceVeri.coz(File('assets/data/es/ilce.json').readAsStringSync());
SucVeri _suc() => SucVeri.coz(File('assets/data/es/suc.json').readAsStringSync());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting();
    for (final (aile, dosyalar) in [
      ('DejaVu', ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']),
      ('Roboto', ['DejaVuSans.ttf', 'DejaVuSans-Bold.ttf']),
      ('DejaVuSerif', ['DejaVuSerif.ttf', 'DejaVuSerif-Bold.ttf']),
    ]) {
      final y = FontLoader(aile);
      for (final d in dosyalar) {
        y.addFont(Future.value(ByteData.view(File('assets/fonts/$d').readAsBytesSync().buffer)));
      }
      await y.load();
    }
  });
  tearDown(() async {
    await L.sec('tr');
    Para.euro = false;
  });

  test('dil İspanyolcaya geçince veri İspanya, dönünce Türkiye olur', () async {
    await L.sec('es');
    expect((await birimFiyatYukle()).iller.length, 52);
    expect((await ilceYukle()).bul(40.4168, -3.7038).metin, 'Madrid, Madrid');
    expect((await kfeYukle()).turkiye.gorunenAd, 'España');
    expect((await Tufe.yukle())!.oran, 2.32);
    expect((await faizYukle())!.son!.yillikYuzde, 3.373);
    expect((await Adres.yukle()).ilceAdlari('Málaga'), contains('Marbella'));
    expect(araclar.any((a) => a.id == 'sozlesme' || a.id == 'donusum'), isFalse);
    expect(parseLatLng('40.4168, -3.7038'), isNotNull);
    expect(waNumber('612 345 678'), '34612345678');
    await L.sec('tr');
    expect((await birimFiyatYukle()).iller.length, 81);
    expect((await ilceYukle()).ilceSayisi, 973);
    expect((await Tufe.yukle())!.oran, isNot(2.32));
    expect(araclar.any((a) => a.id == 'sozlesme'), isTrue);
    expect(parseLatLng('40.4168, -3.7038'), isNull);
    expect(waNumber('0532 111 22 33'), '905321112233');
  });

  test('fiyat, bölge serisi ve suç verisi aynı il adlarını kullanır', () async {
    await L.sec('es');
    final sinir = _sinir(), suc = _suc(), kfe = await kfeYukle(), bf = await birimFiyatYukle();
    final adres = await Adres.yukle();
    final iller = {for (final y in sinir.yerler) if (y.ilMi) y.ad};
    expect(iller.length, 52);
    for (final il in iller) {
      expect(bf.seri('bie_birimfiyat', il), isNotNull, reason: il);
      expect(kfe.ilSerisi(il), isNotNull, reason: il);
      expect(suc.il(il), isNotNull, reason: il);
      expect(adres.ilceAdlari(il), isNotEmpty, reason: il);
    }
    expect(kfe.ilSerisi('Málaga')!.gorunenAd, 'Andalucía');
    // Suç verisindeki her belediyenin haritada karşılığı var.
    final yer = {for (final h in sinir.halkalar()) '${h.$1}|${h.$2}'};
    final b = (jsonDecode(File('assets/data/es/suc.json').readAsStringSync())['belediyeler'] as Map).keys;
    expect(b.length, 429);
    expect(b.where((k) => !yer.contains(k)), isEmpty);
  });

  test('bilinen yerler doğru belediyeye düşer; sınır dışı kabul edilmez', () {
    final v = _sinir();
    for (final (e, b, m) in [
      (41.3874, 2.1686, 'Barcelona, Barcelona'),
      (36.5101, -4.8825, 'Marbella, Málaga'),
      (28.1235, -15.4363, 'Las Palmas de Gran Canaria, Las Palmas'),
      (39.5696, 2.6502, 'Palma, Illes Balears'),
      (43.2630, -2.9350, 'Bilbao, Bizkaia'),
      (42.7386, -2.7000, 'Condado de Treviño, Burgos'),
    ]) {
      expect(v.bul(e, b).metin, m);
    }
    expect(v.bul(38.7223, -9.1393).ilce, isNull); // Lizbon
    expect(v.bul(43.6047, 1.4442).ilce, isNull); // Toulouse
  });

  test('suç rengi: kırmızı yüksek, sarı orta, yeşil düşük; küçük yerde il ortalaması', () {
    final s = _suc();
    expect(s.ulke, 40.4); // Bakanlığın açıkladığı oranla aynı
    expect(s.seviye(s.ulke * 1.21), SucSeviye.yuksek);
    expect(s.seviye(s.ulke), SucSeviye.orta);
    expect(s.seviye(s.ulke * 0.79), SucSeviye.dusuk);
    expect(s.bul(const IlceYeri('Barcelona', 'El Prat de Llobregat'))!.oran, 149.9);
    final kucuk = s.bul(const IlceYeri('Madrid', 'Patones'))!;
    expect((kucuk.ilMi, kucuk.oran), (true, s.il('Madrid')));
  });

  test('Madrid 80 m²: kamu verisi € ile yazılır', () async {
    await L.sec('es');
    final t = devletTahmini(await birimFiyatYukle(), il: 'Madrid', tur: 'daire', islem: 'satilik', m2: 80);
    expect(t.toplam, closeTo(327168, 0.5));
    expect(Ulke.para(t.toplam!), contains('€'));
    expect(t.kaynak, contains('Ministerio de Vivienda'));
    expect(devletTahmini(await birimFiyatYukle(), il: 'Madrid', tur: 'daire', islem: 'kiralik', m2: 80).tamam, isFalse);
  });

  test('para birimi: kayıt yokken ülkeyi izler, TL kayıt varken € olmaz', () async {
    final bos = AppState(_BosDb());
    await L.sec('es');
    expect(Para.simge, '€');
    expect(tl(1000), contains('€'));
    expect(L.t('valuation.n_emsal_kullanildi'), isNot(contains('₺')));
    await L.sec('tr');
    expect(tl(1000), contains('₺'));
    await pumpEventQueue();
    bos.dispose();

    final dolu = AppState(_BosDb())..mulkler = [Mulk(baslik: 'Daire', fiyat: 5000000)];
    await L.sec('es');
    expect(tl(5000000), contains('₺'));
    dolu.dispose();
  });

  test('euro kurları: ECB, TL ve ruble', () {
    Para.euro = true;
    final (m, tarih) = Doviz.ecbCoz(
        "<Cube time='2026-12-24'><Cube currency='USD' rate='1.0695'/><Cube currency='TRY' rate='55.1905'/><Cube currency='SEK' rate='11'/></Cube>");
    expect(tarih, '2026-12-24');
    expect(m['USD'], closeTo(0.935, 0.001));
    expect(m['TRY'], closeTo(0.01812, 0.0001));
    expect(m.containsKey('SEK'), isFalse);
    final y = Doviz.yedekCoz('{"rates":{"USD":1,"EUR":0.935,"RUB":80}}');
    expect(y['USD'], closeTo(0.935, 1e-9));
    expect(y['RUB'], closeTo(0.0116875, 1e-9));
    expect(y.containsKey('EUR'), isFalse);
  });

  test('İspanya metinlerinde Türk kurumu kalmaz', () async {
    await L.sec('es');
    final es = (jsonDecode(File('assets/l10n/es.json').readAsStringSync()) as Map).keys.cast<String>();
    final kalan = [
      for (final k in es)
        if (RegExp(r'TCMB|TÜİK|TKGM|Turqu|DASK|Truncgil|₺').hasMatch(L.t(k)) ) k
    ];
    // ₺ yalnızca TL kayıt varken kalır; Para.euro iken € yazılır.
    expect(kalan, ['valuation.n_emsal_kullanildi']);
  });

  Widget sar(Widget w, AppState s) => ChangeNotifierProvider.value(
      value: s, child: MaterialApp(theme: tasarimTemasi(), home: w));

  for (final (ad, w) in [
    ('harita', () => const MapScreen()),
    ('fiyat', () => const KfeScreen()),
    ('piyasa', () => const Scaffold(body: PiyasaSekmesi())),
    ('hesap', () => const CalculatorsScreen(baslangic: 4)),
  ]) {
    testWidgets('$ad ekranı İspanyolca taşmadan açılır', (t) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      late AppState s;
      await t.runAsync(() async {
        s = AppState(_BosDb());
        await L.sec('es');
        await Future.wait([ilceYukle(), ilSinirYukle(), SucVeri.yukle(), kfeYukle(), birimFiyatYukle()]);
      });
      await t.pumpWidget(sar(w(), s));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(seconds: 1));
      if (ad == 'harita') {
        expect(find.byKey(const ValueKey('suc-katmani')), findsOneWidget);
        await t.tapAt(const Offset(180, 260));
        await t.pump(const Duration(milliseconds: 400));
        for (var i = 0; i < 3; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const ValueKey('suc-karti')), findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    });
  }
}
