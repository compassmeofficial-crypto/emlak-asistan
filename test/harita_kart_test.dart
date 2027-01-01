// Masaüstü harita: her portföy işaretli görünür, kartında müşterileri olur, noktaya müşteri atanır.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/arazi_uc.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ag_ortak.dart';
import 'package:emlak_asistan/masaustu/harita.dart';
import 'package:emlak_asistan/masaustu/harita_kart.dart';
import 'package:emlak_asistan/masaustu/kabuk.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializeDateFormatting);
  late Directory kok;
  late AppState s;
  final ag = AgMotor.ornek;

  Future<void> kur() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('harita_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    s = AppState(await Db.open(path: p.join(kok.path, 'h.db')));
    await s.load();
    await s.setPro(true);
    ag.kokKlasor = kok;
    await ag.baslat(s);
    for (final (ad, tur) in [('Örnek Sahip', 'satici'), ('Örnek Merve', 'alici'), ('Örnek Selim', 'alici')]) {
      await s.saveMusteri(Musteri(ad: ad, tur: tur));
    }
    int no(String ad) => s.musteriler.firstWhere((k) => k.ad == ad).id!;
    await s.saveMulk(Mulk(
        baslik: 'Deniz manzaralı 3+1', fiyat: 12500000, il: 'Muğla', ilce: 'Bodrum', enlem: 37.100, boylam: 27.290, sahipMusteriId: no('Örnek Sahip')));
    await s.saveMulk(Mulk(baslik: 'Bahçeli villa', fiyat: 21000000, il: 'Muğla', ilce: 'Bodrum', enlem: 37.108, boylam: 27.262));
    await s.saveMulk(Mulk(baslik: 'Konumsuz arsa', fiyat: 5000000, il: 'Muğla'));
    await s.saveRandevu(Randevu(
        tur: 'gosterim', baslangic: DateTime.now().add(const Duration(days: 3)), musteriId: no('Örnek Merve'), mulkId: s.mulkler.last.id));
  }

  Future<void> bitir() async {
    await ag.sifirla();
    await s.db.db.close();
    await kok.delete(recursive: true);
  }

  Mulk deniz() => s.mulkler.firstWhere((m) => m.baslik.startsWith('Deniz'));
  Musteri kisi(String ad) => s.musteriler.firstWhere((k) => k.ad == ad);

  test('müşteri sırası, ilgi ekleme ve yalnızca haritadan ekleneni kaldırma', () async {
    await kur();
    expect([for (final k in mulkMusterileri(s, deniz())) '${k.musteri.ad}:${k.bag}'], ['Örnek Sahip:sahip', 'Örnek Merve:randevu']);
    final selim = kisi('Örnek Selim');
    await s.ilgiEkle(selim.id!, deniz());
    var son = mulkMusterileri(s, deniz()).last;
    expect((son.musteri.ad, son.bag, son.kaldirilir), ('Örnek Selim', 'ilgi', true));
    expect((await s.aktiviteOf(selim.id!)).single.not, 'Deniz manzaralı 3+1');
    // Teklif notu da varsa bağ gerçek kayda dayanır: haritadan kaldırılamaz, not silinmez.
    await s.addAktivite(Aktivite(musteriId: selim.id, mulkId: deniz().id, tur: 'teklif'));
    son = mulkMusterileri(s, deniz()).last;
    expect(son.kaldirilir, isFalse);
    await s.ilgiKaldir(selim.id!, deniz().id!);
    expect((await s.aktiviteOf(selim.id!)).single.tur, 'teklif');
    await bitir();
  });

  test('müşteri konumu: her tür için bir yer, yeniden atanınca taşınır, program açılınca durur', () async {
    await kur();
    final id = kisi('Örnek Merve').id!;
    await ag.konumKaydet(id, 'arama', 37.1, 27.2, 'Bodrum, Muğla');
    await ag.konumKaydet(id, 'adres', 37.2, 27.3, '');
    await ag.konumKaydet(id, 'arama', 37.15, 27.25, 'Bodrum, Muğla');
    expect(ag.musteriKonumlari, hasLength(2));
    ag.musteriKonumlari = [];
    await ag.baslat(s);
    expect(ag.musteriKonumlari.firstWhere((k) => k.tur == 'arama').enlem, 37.15);
    expect(await s.db.db.query('ag_giden'), isEmpty);
    await ag.konumSil(ag.musteriKonumlari.first.id);
    expect(ag.musteriKonumlari, hasLength(1));
    expect(Yetki.gerekli('ag_musteri_konum', 'guncelle'), Yetki.musteriDuzenle);
    await bitir();
  });

  test('yan yana portföylerde kartlar üst üste binmez, hiçbiri işaretsiz kalmaz', () {
    const a = Offset(300, 300);
    Map<int, int> b(Offset o, {bool kartli = true, int? secili}) =>
        MulkIsaretleri.boylar([(1, a), (2, o)], kartli: kartli, secili: secili);
    expect(b(const Offset(800, 300)), {1: 2, 2: 2});
    expect(b(const Offset(420, 300)), {1: 2, 2: 0});
    expect(b(const Offset(380, 300)), {1: 1, 2: 0});
    expect(b(const Offset(320, 305)), {1: 0, 2: 0});
    expect(b(const Offset(320, 305), secili: 2), {1: 0, 2: 1});
    expect(b(const Offset(800, 300), kartli: false), {1: 1, 2: 1});
  });

  testWidgets('kayıtlı portföy noktaya yerleşir, konumu olan sorar; aranan bölge için talep açılır', (t) async {
    await t.runAsync(kur);
    late BuildContext c;
    await t.pumpWidget(ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(home: Builder(builder: (x) {
        c = x;
        return const SizedBox();
      })),
    ));
    Future<void> sec(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
      // Kayıt birkaç veritabanı adımında biter; her adım için sıra verilir.
      for (var i = 0; i < 15; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pumpAndSettle();
      }
    }

    const nokta = LatLng(37.03, 27.43);
    mulkYerlestir(c, nokta, il: 'İzmir', ilce: 'Bodrum');
    await t.pumpAndSettle();
    await sec(find.text('Konumsuz arsa'));
    final arsa = s.mulkler.firstWhere((m) => m.baslik == 'Konumsuz arsa');
    expect((arsa.enlem, arsa.boylam, arsa.il, arsa.ilce), (37.03, 27.43, 'Muğla', 'Bodrum'));

    mulkYerlestir(c, nokta);
    await t.pumpAndSettle();
    await sec(find.text('Bahçeli villa'));
    await sec(find.text('Vazgeç').last);
    expect(s.mulkler.firstWhere((m) => m.baslik == 'Bahçeli villa').enlem, 37.108);

    musteriAta(c, nokta, yer: 'Bodrum, Muğla', ilce: 'Bodrum');
    await t.pumpAndSettle();
    await sec(find.text('Örnek Merve'));
    await sec(find.byKey(const ValueKey('konum-arama')));
    expect(s.taleplerOf(kisi('Örnek Merve').id!).single.ilce, 'Bodrum');
    expect(ag.musteriKonumlari.single.yer, 'Bodrum, Muğla');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(bitir);
  });

  testWidgets('harita: kartlar fareyi beklemeden görünür, tıklayınca müşteriler, noktaya müşteri atanır', (t) async {
    t.view.physicalSize = const Size(1700, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(kur);
    MasaustuSecim.mulk.value = deniz().id;
    await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: ag)],
      child: const MaterialApp(home: Scaffold(body: MHarita())),
    ));
    Future<void> bekle() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }

    await bekle();
    final kart = find.byKey(ValueKey('kart-${deniz().id}'));
    expect(kart, findsOneWidget);
    expect(find.descendant(of: kart, matching: find.text('Deniz manzaralı 3+1')), findsOneWidget);
    expect(find.descendant(of: kart, matching: find.text('2')), findsOneWidget);
    expect(find.byKey(ValueKey('kart-${s.mulkler.firstWhere((m) => m.baslik == 'Bahçeli villa').id}')), findsOneWidget);

    // Fare üzerine gelince özet, çekilince kaybolur.
    final fare = await t.createGesture(kind: PointerDeviceKind.mouse);
    await fare.addPointer(location: Offset.zero);
    await fare.moveTo(t.getCenter(kart));
    await t.pump();
    await t.pump();
    expect(find.byType(MulkOzetKarti), findsOneWidget);
    await fare.moveTo(const Offset(5, 5));
    await t.pump();
    await t.pump();
    expect(find.byType(MulkOzetKarti), findsNothing);
    await fare.removePointer();

    // Tıklayınca müşterileriyle büyük kart; harita yerinde.
    await t.tapAt(t.getCenter(kart));
    await t.pump(const Duration(milliseconds: 400));
    await bekle();
    expect(find.byType(MulkBilgiKarti), findsOneWidget);
    expect(find.text('Örnek Sahip'), findsOneWidget);
    expect(find.text('Örnek Merve'), findsOneWidget);
    await t.runAsync(() => s.ilgiEkle(kisi('Örnek Selim').id!, deniz()));
    await t.pump();
    expect(find.text('Örnek Selim'), findsOneWidget);
    expect(t.takeException(), isNull);

    // Haritaya tıklayınca kapanır, bir daha tıklayınca nokta kartı açılır.
    final bos = t.getTopLeft(find.byType(MHarita)) + const Offset(150, 500);
    await t.tapAt(bos);
    await t.pump(const Duration(milliseconds: 400));
    await bekle();
    expect(find.byType(MulkBilgiKarti), findsNothing);
    expect(find.byType(BosNoktaKarti), findsNothing);
    await t.tapAt(bos);
    await t.pump(const Duration(milliseconds: 400));
    await bekle();
    expect(find.byType(BosNoktaKarti), findsOneWidget);
    // Panelde ufak 3D yüklenirken işareti döner: durması beklenmez.
    Future<void> gecis() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.tap(find.text('Müşteri ata'));
    await gecis();
    await t.tap(find.text('Örnek Merve').last);
    await gecis();
    await t.tap(find.byKey(const ValueKey('konum-arama')));
    await gecis();
    await bekle();
    expect(ag.musteriKonumlari.single.tur, 'arama');
    expect(find.byType(MusteriIsareti), findsOneWidget);
    expect(find.byType(BosNoktaKarti), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(bitir);
  });

  testWidgets('3D harita düğmesi: açılır, tam ekran olur, düz haritaya dönülür; karne düğmesi vardır', (w) async {
    w.view.physicalSize = const Size(1440, 900);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.runAsync(kur);
    await w.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: ag)],
      child: const MaterialApp(home: Scaffold(body: MHarita())),
    ));
    await w.pump(const Duration(milliseconds: 300));
    expect(find.text(L.t('karne.baslik')), findsOneWidget);
    await w.tap(find.text(L.t('uc.harita')));
    await w.pump(const Duration(milliseconds: 300));
    expect(find.byType(TurkiyeUcEkrani), findsOneWidget);
    await w.tap(find.byIcon(Icons.fullscreen_rounded));
    for (var i = 0; i < 8; i++) {
      await w.pump(const Duration(milliseconds: 100));
    }
    expect(w.getSize(find.byType(TurkiyeUcEkrani)).width, 1440);
    Navigator.pop(w.element(find.byType(TurkiyeUcEkrani)));
    for (var i = 0; i < 8; i++) {
      await w.pump(const Duration(milliseconds: 100));
    }
    await w.tap(find.text(L.t('uc.duz_harita')));
    await w.pump(const Duration(milliseconds: 300));
    // Boş noktaya tıklanınca ufak 3D sağda kendiliğinden gelir.
    await w.tapAt(w.getTopLeft(find.byType(FlutterMap)) + const Offset(120, 520));
    await w.pump(const Duration(milliseconds: 400));
    expect(find.byType(AraziOnizleme), findsOneWidget);
    expect(w.getSize(find.byType(AraziOnizleme)).height, greaterThan(200));
    await w.pump(const Duration(milliseconds: 300));
    expect(find.byType(TurkiyeUcEkrani), findsNothing);
    expect(w.takeException(), isNull);
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 30));
    await w.runAsync(bitir);
  });
}
