// 3D Türkiye: kare çözülür, bakışa göre kademe seçilir, ekran 20 dilde açılır, gezilir, aranır, portföy görünür.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kat_bolgesi.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/matching.dart' show trFold;
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/turkiye_uc.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const n = UcKare.n;

/// Kuzeyi kara, güneyi deniz olan kareler.
class _Sahte extends UcVeri {
  _Sahte({this.kapali = false});
  bool kapali;
  List<UcYer> koyler = const [];

  @override
  Future<Uint8List?> ham(String yol) async => null;

  @override
  Future<Uint8List?> manzaraKare(int k, int y, int x) async =>
      kapali ? null : (Uint8List(2 * n * n)..fillRange(n * n, 2 * n * n, 30));

  @override
  Future<List<UcYer>> yerler() async => koyler;

  @override
  Future<UcKare?> kare(int k, int y, int x) async {
    if (kapali) return null;
    final h = (1 << k) / 1200;
    final r = Int16List(n * n), s = Uint8List(n * n), yp = Uint8List(n * n);
    for (var i = 0; i < n * n; i++) {
      final e = (y * n + i ~/ n) * h;
      s[i] = e < 37 ? 255 : 20;
      r[i] = e < 37 ? 0 : 300;
    }
    return UcKare(r, s, yp);
  }

  @override
  Future<List<UcAd>> adlar(UcBakis b) async =>
      const [UcAd('Ankara', 39.92, 32.85, 0), UcAd('Bodrum', 37.03, 27.43, 2)];
}

const _koyler = [
  ('Yalıkavak', 'Bodrum, Muğla', 37.1, 27.29),
  ('Yalı', 'Kepez, Çanakkale', 40.1, 26.4),
  ('Yalıköy', 'Çatalca, İstanbul', 41.5, 28.3),
  ('Aşağıyalı', 'Ula, Muğla', 37.1, 28.4),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Sahte saatin dışında bir kez okunur; sonra her ekran hazır bulur.
  late KatBolgesi kat;
  setUpAll(() async => kat = await KatBolgesi.yukle());

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  final koyler = [for (final (a, u, e, b) in _koyler) UcYer(a, u, e, b, trFold(a))];

  test('arama: tam ad, sonra başlayan, sonra içeren; ilçeyle daraltılır', () {
    List<String> ara(String y) => [for (final x in UcVeri.ara(koyler, y)) x.ad];
    expect(ara('YALI'), ['Yalı', 'Yalıkavak', 'Yalıköy', 'Aşağıyalı']);
    expect(ara('yali bodrum'), ['Yalıkavak']);
    expect(ara('Yalıkavak, Muğla'), ['Yalıkavak']);
    expect(ara('y'), isEmpty);
  });

  test('kare çözülür; eksi yükseklik ve satır farkları doğru', () {
    final p = Uint8List(4 * n * n);
    void fark(int i, int v) {
      p[i] = v & 255;
      p[n * n + i] = (v >> 8) & 255;
    }

    fark(0, -5);
    fark(3, 3005);
    fark(n, 40);
    p[2 * n * n + 7] = 254;
    p[3 * n * n + 7] = 33;
    final k = UcKare.coz(gzip.encode(p));
    expect([k.rakim[0], k.rakim[2], k.rakim[3], k.rakim[n - 1], k.rakim[n]], [-5, -5, 3000, 3000, 40]);
    expect((k.sinif[7], k.yapi[7]), (254, 33));
    final c = k.ceyrek(0, 0);
    expect((c.sinif[14], c.sinif[15], c.sinif[16]), (254, 254, 0));
  });

  test('kademe uzaklıkla artar', () {
    UcBakis b(double o) => UcBakis(39, 35, o, 0, 1);
    expect(b(9).kademe, -2);
    expect(b(30).kademe, 0);
    expect(b(4300).kademe, 6);
    expect(b(2).kademe, -4);
    var once = -4;
    for (var o = 0.7; o < 5000; o *= 1.1) {
      expect(b(o).kademe, greaterThanOrEqualTo(once));
      once = b(o).kademe;
    }
  });

  test('deniz ve göl mavi, kara değil, orman yeşil; kenar yalnızca istenince solar', () {
    const m = 121, g = 242;
    final p = UcPencere(0, 44400, 32760, m);
    for (var i = m * (m ~/ 2); i < m * m; i++) {
      final gol = i ~/ m > 90 && i % m > 30 && i % m < 90;
      p.sinif[i] = gol ? 253 : 10;
      p.rakim[i] = 100;
      if (i % m < 20) p.ortu[i] = 1;
    }
    int o(int sat, int sut) => (sat * g + sut) * 4;
    for (final solma in [true, false]) {
      final r = UcResim.boya(p, 0, 0, 0.5, g, 0.01, 0.01, manzara: false, solma: solma);
      for (final su in [o(50, 120), o(212, 120)]) {
        expect(r[su + 2], greaterThan(r[su] + 60));
      }
      final kara = o(150, 120), orman = o(150, 30);
      expect(r[kara + 1], greaterThan(r[kara + 2]));
      expect(r[orman], lessThan(r[kara]));
      expect(r[o(0, 0) + 3], solma ? 0 : 255);
    }
  });

  Uint8List dosya(List<int> v) => Uint8List.fromList(gzip.encode(Int16List.fromList(v).buffer.asUint8List()));

  test('çizgi ve bina karesi çözülür, dışarıda kalan atılır', () {
    final v = UcResim.coz([
      UcDosya(dosya([3, 3, 0, 0, 8192, 0, 0, 8192]), 100, 10, 20, 0, 0, false),
      UcDosya(dosya([1000, 1000, 160, 0, 0, 160, 0, 30000, 100, 5, 0, 0, 5, 0]), 100, 10, 20, 0, 0, true),
    ], 150);
    expect(v[3], [10, 20, 60, 20, 60, 20, 60, 70]);
    expect(v[90]!.length, 12); // ikinci bina resmin dışında
  });

  test('fırça: çizgi boyanır, ek yeri koyulaşmaz, saydam yere değmez', () {
    const g = 40;
    final px = Uint8List(g * g * 4)..fillRange(0, g * g * 4, 255);
    for (var i = 0; i < g * 5; i++) {
      px.fillRange(i * 4, i * 4 + 4, 0); // ilk beş satır saydam
    }
    UcFirca(px, g).hat(Float32List.fromList([5, 20, 20, 20, 20, 20, 35, 20, 20, 0, 20, 10]), 4, 0x80000000);
    List<int> p(int y, int x) => px.sublist((y * g + x) * 4, (y * g + x) * 4 + 4);
    expect(p(20, 12).first, closeTo(127, 2));
    expect(p(20, 20), p(20, 12), reason: 'ek yeri');
    expect(p(30, 12), [255, 255, 255, 255]);
    expect(p(2, 20), [0, 0, 0, 0]);
    expect(p(8, 20).first, closeTo(127, 2));
  });

  test('kademe sınırda gidip gelmez', () {
    for (var o = 0.7; o < 4000; o *= 1.07) {
      final b = UcBakis(39, 35, o, 0, 1);
      expect(b.kademeyle(b.kademe), b.kademe);
    }
    expect(const UcBakis(39, 35, 53, 0, 1).kademeyle(0), 0); // hücre 1,74 piksel
    expect(const UcBakis(39, 35, 70, 0, 1).kademeyle(0), 1);
  });

  test('bina ayağa kalkar: ölçülmüş boy, kat sayısı, tahmin', () {
    final p = UcPencere(0, 44398, 32878, 64); // 37,00 27,40, iki hücre payla
    p.rakim.fillRange(0, 4096, 50);
    p.yapi.fillRange(0, 4096, 40);
    final d = UcYapilar.coz([
      UcDosya(dosya([100, 100, 50, 0, 0, 40, 125, 300, 300, 50, 0, 0, 40, -4, 600, 600, 50, 0, 0, 40, 0, 16000, 16000, 50, 0, 0, 40, 0]), 0, 0, 0, 740, 548, true),
    ], p, 37.0, 27.4, 0.04);
    const n = UcYapilar.boy;
    expect(d.length, 3 * n, reason: 'sonuncu pencerenin dışında');
    expect(d[7], 12.5);
    expect(d[n + 7], closeTo(12.6, 0.001));
    expect(d[2 * n + 7], inInclusiveRange(14, 18));
    expect(d[6], 50);
    expect(UcYapilar.tahmin(30, 50, 0, 1), 3);
    expect(UcYapilar.tahmin(200, 5, 0, 0), lessThan(UcYapilar.tahmin(200, 50, 0, 0)));
  });

  Future<void> bekle(WidgetTester w, bool Function() olana) async {
    for (var i = 0; i < 200 && !olana(); i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await w.pump(const Duration(milliseconds: 50));
    }
    expect(olana(), isTrue);
  }

  UcCizer cizer(WidgetTester w) =>
      w.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<UcCizer>().single;
  bool cizildi(WidgetTester w) => w.widgetList<CustomPaint>(find.byType(CustomPaint)).any((c) => c.painter is UcCizer);

  test('manzara: kat katmanı kara hücrelere yazılır, denize dokunmaz; inmezse null', () async {
    final v = _Sahte();
    final p = (await v.pencere(0, 44380, 32870, 40))!;
    expect(await v.manzaraIsle(p, 2), isTrue);
    expect([p.sinif[0], p.sinif[39 * 40]], [255, 0]);
    final q = (await v.pencere(0, 44380, 32870, 40))!;
    await v.manzaraIsle(q, 5);
    expect([q.sinif[0], q.sinif[39 * 40]], [255, 30]);
    v.kapali = true;
    expect(await v.manzaraIsle(q, 5), isFalse);
  });

  testWidgets('noktaya iner, manzaraya geçer, ülkeye geri çıkar', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    final v = _Sahte();
    await w.pumpWidget(MaterialApp(home: TurkiyeUcEkrani(enlem: 37.03, boylam: 28.33, yer: 'Akyaka', veri: v)));
    await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0);
    await w.tap(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(2)})));
    await bekle(w, () => cizer(w).a.kat == 2);
    expect(find.text(L.t('uc.manzara_not')), findsOneWidget);
    expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), findsNothing);
    await w.ensureVisible(find.text(L.t('karne.daha_kat')));
    await w.pump(const Duration(milliseconds: 400));
    await w.tap(find.text(L.t('karne.daha_kat')));
    await bekle(w, () => cizer(w).a.kat == 5);
    expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), findsOneWidget);
    expect(find.text(L.t('karne.manzara_yuksek')), findsOneWidget);
    final once = cizer(w).b;
    await w.dragFrom(const Offset(180, 400), const Offset(0, 90));
    await w.pump();
    expect(cizer(w).b.enlem, greaterThan(once.enlem));
    for (var i = 0; i < 8; i++) {
      final a = await w.startGesture(const Offset(140, 350)), b = await w.startGesture(const Offset(220, 350));
      await a.moveBy(Offset(-30.0 + 8 * i, 30));
      await b.moveBy(Offset(30, -30.0 - 6 * i));
      await w.pump();
      await a.up();
      await b.up();
    }
    expect(cizer(w).b.yon, isNot(once.yon));
    expect(cizer(w).b.egim, inInclusiveRange(0.36, math.pi / 2));
    await w.tap(find.byIcon(Icons.public_rounded));
    await bekle(w, () => cizer(w).a.kademe == 6 && cizer(w).b.olcek > 4000);
    expect(w.takeException(), isNull);
  });

  testWidgets("5. kat açıkken Bodrum'a kayınca 2. kata döner", (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    // Bodrum ilçesinin doğu sınırının hemen dışı
    var b = 27.43;
    while (kat.durum(37.06, b) == KatDurumu.sinirli) {
      b += 0.001;
    }
    await w.pumpWidget(MaterialApp(home: TurkiyeUcEkrani(enlem: 37.06, boylam: b + 0.002, yer: 'Sınır', veri: _Sahte())));
    await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0);
    await w.tap(find.text(L.t('karne.daha_kat')), warnIfMissed: false);
    await bekle(w, () => cizer(w).a.kat == 5);
    for (var i = 0; i < 40 && kat.durum(cizer(w).b.enlem, cizer(w).b.boylam) != KatDurumu.sinirli; i++) {
      await w.dragFrom(const Offset(100, 400), const Offset(160, 0));
      await w.pump(const Duration(milliseconds: 50));
    }
    expect(kat.durum(cizer(w).b.enlem, cizer(w).b.boylam), KatDurumu.sinirli);
    await bekle(w, () => cizer(w).a.kat == 2);
    expect(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(5)})), findsNothing);
    expect(find.text(L.t('karne.daha_kat')), findsNothing);
  });

  testWidgets('savrulan harita süzülüp durur, dokununca hemen durur; uzaklaşınca altta boşluk kalmaz', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    await w.pumpWidget(MaterialApp(home: TurkiyeUcEkrani(enlem: 39.92, boylam: 32.8, veri: _Sahte())));
    bool dolu() => [cizer(w).a, ...cizer(w).altlar].any((x) => x.doldurur(cizer(w).b, const Size(360, 560)));
    await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0 && cizer(w).altlar.isNotEmpty);
    Future<void> savur() => w.flingFrom(const Offset(180, 400), const Offset(0, 120), 1500);
    await savur();
    final birak = cizer(w).b.enlem;
    await w.pump(const Duration(milliseconds: 16));
    await w.pump(const Duration(milliseconds: 100));
    final kayan = cizer(w).b.enlem;
    expect(kayan, greaterThan(birak));
    await bekle(w, () => !w.binding.hasScheduledFrame);
    final duran = cizer(w).b.enlem;
    expect(duran, greaterThan(kayan));
    await savur();
    await w.pump(const Duration(milliseconds: 16));
    await w.pump(const Duration(milliseconds: 60));
    final p = await w.startGesture(const Offset(180, 300));
    final tutulan = cizer(w).b.enlem;
    await w.pump(const Duration(milliseconds: 200));
    expect(cizer(w).b.enlem, tutulan);
    await p.up();
    // Geniş pencere önceden hazır: iki kat uzaklaşınca yenisi beklenmeden her yer dolu.
    await bekle(w, () => cizer(w).altlar.isNotEmpty && !w.binding.hasScheduledFrame);
    final once = cizer(w).b.olcek;
    final x = await w.startGesture(const Offset(80, 350)), y = await w.startGesture(const Offset(280, 350));
    for (var i = 0; i < 5; i++) {
      await x.moveBy(const Offset(12, 0));
      await y.moveBy(const Offset(-12, 0));
      await w.pump(const Duration(milliseconds: 16));
      expect(dolu(), isTrue);
    }
    await x.up();
    await y.up();
    expect(cizer(w).b.olcek, greaterThan(once * 1.5));
    expect(cizer(w).altlar.every((a) => a.kademe < 6), isTrue, reason: 'ülkenin bulanık zemini görünmez');
    await w.pumpWidget(const SizedBox());
    expect(w.takeException(), isNull);
  });

  testWidgets('köy aranır, seçilince oraya uçulur', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    final v = _Sahte()..koyler = koyler;
    await w.pumpWidget(MaterialApp(home: TurkiyeUcEkrani(veri: v)));
    await bekle(w, () => cizildi(w));
    await w.tap(find.byIcon(Icons.search_rounded));
    await w.pump();
    await w.enterText(find.byType(TextField), 'yalıkav');
    await bekle(w, () => find.text('Yalıkavak').evaluate().isNotEmpty);
    expect(find.text('Bodrum, Muğla'), findsOneWidget);
    await w.tap(find.text('Yalıkavak'));
    await bekle(w, () => (cizer(w).b.olcek - 16).abs() < 1e-6 && cizer(w).a.kademe == -1);
    expect(cizer(w).b.enlem, closeTo(37.1, 0.001));
    expect(cizer(w).secili?.ad, 'Yalıkavak');
    // İlçe: çevrimdışı sınırlardan, merkezi biliniyorsa merkeze
    await w.tap(find.byIcon(Icons.search_rounded));
    await w.pump();
    await w.enterText(find.byType(TextField), 'bodrum');
    await bekle(w, () => find.widgetWithText(ListTile, 'Bodrum').evaluate().isNotEmpty);
    await w.tap(find.widgetWithText(ListTile, 'Bodrum').first);
    await bekle(w, () => cizer(w).secili?.ad == 'Bodrum' && cizer(w).b.enlem == 37.03);
    expect(w.takeException(), isNull);
  });

  testWidgets('portföy: uzakta tek işarette toplanır, dokununca yaklaşır, tekine dokununca mülk açılır', (w) async {
    w.view.physicalSize = const Size(360, 700);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    Mulk m(int id, double e, double b) => Mulk(id: id, baslik: 'Örnek $id', il: 'Muğla', ilce: 'Bodrum', enlem: e, boylam: b, fiyat: 100);
    final kok = Directory.systemTemp.createTempSync('uc');
    addTearDown(() => kok.deleteSync(recursive: true));
    final db = (await w.runAsync(() => Db.open(path: '${kok.path}/a.db')))!;
    addTearDown(db.db.close);
    final s = AppState(db)..mulkler = [m(1, 37.10, 27.30), m(2, 37.13, 27.36), Mulk(id: 3, baslik: 'Konumsuz')];
    await w.pumpWidget(ChangeNotifierProvider.value(value: s, child: MaterialApp(home: TurkiyeUcEkrani(veri: _Sahte()))));
    await bekle(w, () => cizildi(w) && cizer(w).b.yon == 0);
    Offset yer(UcKume k) => w.getTopLeft(find.byWidgetPredicate((x) => x is CustomPaint && x.painter is UcCizer)) + k.bas;
    expect(cizer(w).kumeler.single.mulkler.length, 2);
    for (var i = 0; i < 6 && cizer(w).kumeler.length == 1; i++) {
      final once = cizer(w).b.olcek;
      await w.tapAt(yer(cizer(w).kumeler.single));
      await bekle(w, () => cizer(w).b.olcek < once * 0.26);
    }
    expect(cizer(w).kumeler.length, 2);
    await w.tapAt(yer(cizer(w).kumeler.first));
    await bekle(w, () => find.textContaining('Örnek').evaluate().isNotEmpty);
    expect(find.text('Örnek 1'), findsOneWidget);
    expect(w.takeException(), isNull);
  });

  testWidgets('20 dilde açılır; bağlantı yoksa yeniden denenir', (w) async {
    w.view.physicalSize = const Size(320, 600);
    w.view.devicePixelRatio = 1;
    addTearDown(w.view.reset);
    addTearDown(() => L.sec('tr'));
    for (final d in kDiller) {
      await w.runAsync(() => L.sec(d.kod));
      final v = _Sahte(kapali: d.kod == 'tr');
      await w.pumpWidget(MaterialApp(key: UniqueKey(), home: TurkiyeUcEkrani(veri: v)));
      if (v.kapali) {
        await bekle(w, () => find.text(L.t('cevre.yenile')).evaluate().isNotEmpty);
        v.kapali = false;
        await w.tap(find.text(L.t('cevre.yenile')));
      }
      await bekle(w, () => cizildi(w));
      expect(find.text(L.t('uc.turkiye')), findsOneWidget, reason: d.kod);
      expect(w.takeException(), isNull, reason: d.kod);
    }
  });

  group('bilgisayar', () {
    Future<TestPointer> ac(WidgetTester w) async {
      w.view.physicalSize = const Size(1400, 800);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.reset);
      final e = TurkiyeUcEkrani(enlem: 37.03, boylam: 28.33, yer: 'Akyaka', veri: _Sahte(), fare: true);
      await w.pumpWidget(const MaterialApp(home: Scaffold(body: Text('arka'))));
      Navigator.push(w.element(find.text('arka')), MaterialPageRoute<void>(builder: (_) => e));
      await w.pump(const Duration(milliseconds: 400));
      await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0);
      final f = TestPointer(1, PointerDeviceKind.mouse);
      await w.sendEventToBinding(f.hover(const Offset(1000, 500)));
      return f;
    }

    Future<void> dur(WidgetTester w) async {
      for (var i = 0; i < 80; i++) {
        await w.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('tekerlek farenin altındaki yere yaklaştırır, geri çevirince uzaklaştırır', (w) async {
      final f = await ac(w);
      final boy = w.getSize(find.byWidgetPredicate((x) => x is CustomPaint && x.painter is UcCizer));
      final ust = w.getTopLeft(find.byWidgetPredicate((x) => x is CustomPaint && x.painter is UcCizer));
      final yer = const Offset(1000, 500) - ust;
      final ilk = cizer(w).b, hedef = UcIzdusum(ilk, boy).zemin(yer);
      for (var i = 0; i < 4; i++) {
        await w.sendEventToBinding(f.scroll(const Offset(0, -100)));
        await w.pump(const Duration(milliseconds: 50));
      }
      await dur(w);
      final son = cizer(w).b, yeni = UcIzdusum(son, boy).zemin(yer);
      expect(son.olcek, lessThan(ilk.olcek * 0.5));
      expect((yeni.$1 - hedef.$1).abs() + (yeni.$2 - hedef.$2).abs(), lessThan(0.002));
      await w.sendEventToBinding(f.scroll(const Offset(0, 300)));
      await dur(w);
      expect(cizer(w).b.olcek, greaterThan(son.olcek * 1.5));
    });

    testWidgets('sağ tuş çevirir, sol tuş gezdirir, artı yaklaştırır, ok gezdirir, Esc kapatır', (w) async {
      await ac(w);
      var b = cizer(w).b;
      final g = await w.startGesture(const Offset(700, 400), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
      await g.moveBy(const Offset(120, 0));
      await g.up();
      await dur(w);
      expect(cizer(w).b.yon, isNot(closeTo(b.yon, 0.1)));
      expect((cizer(w).b.enlem, cizer(w).b.boylam), (b.enlem, b.boylam));
      b = cizer(w).b;
      await w.dragFrom(const Offset(700, 400), const Offset(150, 0), kind: PointerDeviceKind.mouse);
      await dur(w);
      expect(cizer(w).b.boylam, isNot(closeTo(b.boylam, 0.005)));
      expect(cizer(w).b.yon, b.yon);
      b = cizer(w).b;
      await w.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
      await dur(w);
      expect(cizer(w).b.olcek, lessThan(b.olcek * 0.8));
      b = cizer(w).b;
      await w.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await dur(w);
      expect((cizer(w).b.enlem - b.enlem).abs() + (cizer(w).b.boylam - b.boylam).abs(), greaterThan(0.001));
      await w.sendKeyEvent(LogicalKeyboardKey.escape);
      await dur(w);
      expect(find.byType(TurkiyeUcEkrani), findsNothing);
      expect(find.text('arka'), findsOneWidget);
    });

    testWidgets('boş yere tıklayınca işaret tam oraya konur, harita uçmaz', (w) async {
      w.view.physicalSize = const Size(1400, 800);
      w.view.devicePixelRatio = 1;
      addTearDown(w.view.reset);
      (double, double)? nokta;
      await w.pumpWidget(MaterialApp(
        home: StatefulBuilder(
          builder: (_, kur) => TurkiyeUcEkrani(
            enlem: 37.03,
            boylam: 28.33,
            veri: _Sahte(),
            fare: true,
            nokta: nokta,
            onNokta: (e, b) => kur(() => nokta = (e, b)),
          ),
        ),
      ));
      await bekle(w, () => cizildi(w) && cizer(w).b.olcek < 35 && cizer(w).a.kademe == 0);
      await dur(w);
      final once = cizer(w).b;
      final kutu = find.byWidgetPredicate((x) => x is CustomPaint && x.painter is UcCizer);
      final yer = w.getCenter(kutu) + const Offset(180, 90);
      await w.tapAt(yer, kind: PointerDeviceKind.mouse);
      await dur(w);
      expect(nokta, isNotNull);
      final c = cizer(w);
      expect(c.isaret, nokta);
      expect((c.b.enlem, c.b.boylam, c.b.olcek), (once.enlem, once.boylam, once.olcek));
      final p = UcIzdusum(c.b, w.getSize(kutu)).yer(nokta!.$1, nokta!.$2, c.a.yukseklik(nokta!.$1, nokta!.$2) - c.taban);
      expect((p + w.getTopLeft(kutu) - yer).distance, lessThan(4));
    });

    testWidgets('bütün ülkeye çıkınca deniz renkleri kapanır', (w) async {
      await ac(w);
      await w.tap(find.text(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(2)})));
      await bekle(w, () => cizer(w).a.kat == 2);
      await w.tap(find.byIcon(Icons.public_rounded));
      await bekle(w, () => cizer(w).b.olcek > 800 && cizer(w).a.kat == 0);
      expect(cizer(w).altlar.every((x) => x.kat == 0), isTrue);
    });
  });
}
