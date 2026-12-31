// Ofis kodu, katılma isteği, yönetici kodu ve ana makinenin taşınması: gerçek programlar şifreli ağda konuşur.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ofis_kodu.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState anaS, digerS;
  late AgMotor ana, diger;
  late String yonKod;

  Future<(AppState, AgMotor)> ac(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, '$ad.db')));
    await s.load();
    await s.setPro(true);
    await s.setAyar('oto_yedek_klasor', p.join(kok.path, '${ad}_yedek'));
    await s.setAyar('ag_port', '0');
    final m = AgMotor()..kokKlasor = Directory(p.join(kok.path, ad));
    await m.hazirla(s);
    return (s, m);
  }

  Future<void> bekle(bool Function() f, [String neden = '']) async {
    for (var i = 0; i < 150 && !f(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(f(), isTrue, reason: neden);
  }

  String adres(AgMotor m) => '127.0.0.1:${m.sunucu!.port}';

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('ofis_kodu_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => kok.path,
    );
    (anaS, ana) = await ac('ana');
    (digerS, diger) = await ac('diger');
    await anaS.setAyar('giris_kullanici', 'patron');
    await anaS.setAyar('ad', 'Örnek Yönetici');
    await Giris.sifreKaydet(anaS, 'YONETICI-PAROLASI');
    yonKod = await OfisKodu.yoneticiYenile(anaS);
    await ana.anaKur();
  });

  tearDown(() async {
    await diger.sifirla();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await ana.sifirla();
    await digerS.db.db.close();
    await anaS.db.db.close();
    await kok.delete(recursive: true);
  });

  test('kodların biçimi; yönetici kodu açık saklanmaz, yenilenince eskisi geçmez', () async {
    expect(OfisKodu.ofis(anaS), matches(RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')));
    expect(yonKod, matches(RegExp(r'^([A-Z0-9]{4}-){2}[A-Z0-9]{4}$')));
    expect(anaS.ayar.values.any((v) => v.contains(yonKod) || v.contains(OfisKodu.duz(yonKod))), isFalse);
    expect(OfisKodu.yoneticiDogru(anaS, ' ${yonKod.toLowerCase().replaceAll('-', ' ')} '), isTrue);
    await OfisKodu.yoneticiYenile(anaS);
    expect(OfisKodu.yoneticiDogru(anaS, yonKod), isFalse);
  });

  test('danışman ofis koduyla ister, onaya kadar kayıt gelmez, onaylanınca kendi parolasıyla bağlanır', () async {
    await anaS.saveMusteri(Musteri(ad: 'OFISIN-MUSTERISI'));
    final kod = OfisKodu.ofis(anaS);
    expect(await diger.katil(adres(ana), kod, 'Örnek Danışman', 'Ornek.D', 'danisman-parolasi'), isNull);
    expect(digerS.ayar['ag_mod'], 'bekliyor');
    expect(await diger.katilDurum(), 'bekliyor');
    expect(digerS.musteriler, isEmpty);
    expect(await anaS.db.db.query('ag_oturum'), isEmpty);
    expect(await anaS.db.db.query('ag_kullanici'), isEmpty);
    await bekle(() => ana.istekler.length == 1);
    expect(ana.istekler.first.ad, 'Örnek Danışman');
    // Parola ağa ve ana makineye gitmez, yalnızca özeti gider.
    expect(jsonEncode(await anaS.db.db.query('ag_istek')).contains('danisman-parolasi'), isFalse);
    expect(await ana.istekKarar(ana.istekler.first.no, true), isNull);
    expect(ana.istekler, isEmpty);
    expect(await ana.istekKarar(1, true), 'yok');
    expect(await diger.katilDurum(), 'onay');
    await bekle(() => diger.bagli && digerS.musteriler.isNotEmpty);
    expect(diger.rol, 'danisman');
    expect(diger.yonetici, isFalse);
    expect(diger.yerelSifreDogru('danisman-parolasi'), isTrue);
    expect((await ana.kullanicilar()).map((k) => k['kullanici']), ['patron', 'ornek.d']);
    expect(diger.katilma, isNull);
  });

  test('reddedilen istek bağlanamaz; vazgeçince baştan başlar', () async {
    expect(await diger.katil(adres(ana), OfisKodu.ofis(anaS), 'Biri', 'biri', '123456'), isNull);
    await bekle(() => ana.istekler.isNotEmpty);
    await ana.istekKarar(ana.istekler.first.no, false);
    expect(await diger.katilDurum(), 'red');
    expect(await anaS.db.db.query('ag_kullanici'), isEmpty);
    await diger.katilmaktanVazgec();
    expect(digerS.ayar['ag_mod'], '');
  });

  test('yönetici adı ve alınmış ad kullanılamaz; ofis kodu ana makineyi taşıyamaz', () async {
    final kod = OfisKodu.ofis(anaS);
    expect(await diger.katil(adres(ana), kod, 'Sahte', 'PATRON', '123456'), 'var');
    expect(await ana.kullaniciEkle('ayse', 'Ayşe', '123456', 'danisman'), isNull);
    expect(await diger.katil(adres(ana), kod, 'Sahte', 'ayse', '123456'), 'var');
    expect(digerS.ayar['ag_mod'] ?? '', '');
    expect(await diger.ofisiTasi(adres(ana), kod), 'kod');
    expect(ana.ana, isTrue);
  });

  test('beş yanlış kodda bekletir; izinsiz istek kabul edilmez', () async {
    for (var i = 0; i < 5; i++) {
      expect(await diger.katil(adres(ana), 'AAAA-AAA$i', 'Biri', 'biri', '123456'), 'kod');
    }
    expect(await diger.katil(adres(ana), OfisKodu.ofis(anaS), 'Biri', 'biri', '123456'), startsWith('bekle:'));
    final h = TelSertifika.istemci(ana.sunucu!.kimlik.iz);
    for (final yol in ['/katil', '/tasi', '/tasindi', '/tasi-dosya', '/istek-karar', '/istekler']) {
      final r = await h.postUrl(Uri.parse('https://${adres(ana)}$yol'));
      r.write(jsonEncode({'izin': 'x' * 40, 'anahtar': 'x', 'no': 1, 'onay': true}));
      final c = await r.close();
      await c.drain<void>();
      expect(c.statusCode, isIn([401, 403, 404]), reason: yol);
    }
    h.close(force: true);
    expect(await anaS.db.db.query('ag_istek'), isEmpty);
  });

  test('soru tek kullanımlık, süresi dolar, başka sertifikayla alınan kanıt geçmez', () {
    var t = DateTime(2026, 12, 31, 9);
    final d = KodDenetimi((_) => (tuz: 't', ozet: 'gizli'), saat: () => t);
    String k(String soru, String iz) => OfisKodu.kanit('gizli', 'baglanan', 'ofis', 'i' * 20, soru, iz);
    String sor() => d.sor('ofis', 'i' * 20)!['soru'] as String;
    var s = sor();
    final c = d.dogrula(s, k(s, 'IZ'), 'IZ')!;
    expect(d.dogrula(s, k(s, 'IZ'), 'IZ'), isNull);
    expect(d.izinKullan(c['izin'], 'yonetici'), isFalse);
    expect(d.izinKullan(c['izin'], 'ofis'), isTrue);
    expect(d.izinKullan(c['izin'], 'ofis'), isFalse);
    s = sor();
    expect(d.dogrula(s, k(s, 'ARADAKI'), 'IZ'), isNull);
    s = sor();
    t = t.add(const Duration(minutes: 3));
    expect(d.dogrula(s, k(s, 'IZ'), 'IZ'), isNull);
  });

  test('ofis yönetici koduyla yeni ana makineye taşınır, eskisi yönetici olarak bağlanır', () async {
    await anaS.setAyar('ag_gecici', '1');
    await anaS.saveMusteri(Musteri(ad: 'Tasinan'));
    await ana.kullaniciEkle('ayse', 'Ayşe', 'ayse-parola', 'danisman');
    final iz = ana.sunucu!.kimlik.iz, ofis = anaS.ayar['ag_ofis_id'];
    final adimlar = <String>{};
    expect(await diger.ofisiTasi(adres(ana), yonKod, ilerleme: (a, _) => adimlar.add(a)), isNull);
    expect(adimlar, {'hazir', 'indir', 'yaz'});
    expect(diger.ana, isTrue);
    expect(diger.sunucu!.kimlik.iz, iz); // danışman bilgisayarları yeni ana makineyi tanır
    expect(digerS.ayar['ag_ofis_id'], ofis);
    expect(digerS.musteriler.single.ad, 'Tasinan');
    expect(Giris.sifreDogru(digerS, 'YONETICI-PAROLASI'), isTrue);
    expect(digerS.ayar['ag_gecici'] ?? '', '');
    await bekle(() => ana.bagliMod && ana.bagli, 'eski ana makine bağlandı');
    expect(ana.yonetici, isTrue);
    expect(anaS.ayar['ag_ozel_anahtar'], '');
    expect(ana.yerelSifreDogru('YONETICI-PAROLASI'), isTrue);
    await anaS.saveMusteri(Musteri(ad: 'Sonradan'));
    await bekle(() => digerS.musteriler.length == 2, 'yeni kayıt ana makineye gitti');
    expect((await diger.kullanicilar()).map((k) => k['kullanici']), ['patron', 'ayse']);
    // Yönetici kendi bilgisayarından danışman onaylar.
    expect(await digerS.db.db.query('ag_istek'), isEmpty);
    expect(diger.depo, isNotNull);
    await diger.depo!.istekEkle({
      'kullanici': 'mehmet', 'ad': 'Mehmet', 'tuz': 't', 'ozet': 'o', 'cihaz': 'c', 'gizli': 'g' * 40, //
    });
    diger.sunucu!.istekYayini();
    await bekle(() => ana.istekler.length == 1, 'istek yönetici bilgisayarına geldi');
    expect(await ana.istekKarar(ana.istekler.first.no, true), isNull);
    expect((await diger.kullanicilar()).length, 3);
  });

  test('taşıma sırasında kayıt girilirse ofis yeniden alınır, kayıt kaybolmaz', () async {
    await anaS.saveMusteri(Musteri(ad: 'Bir'));
    var girildi = false;
    expect(
      await diger.ofisiTasi(
        adres(ana),
        yonKod,
        ilerleme: (a, _) {
          if (a == 'yaz' && !girildi) {
            girildi = true;
            anaS.saveMusteri(Musteri(ad: 'Araya giren'));
          }
        },
      ),
      isNull,
    );
    expect(digerS.musteriler.map((m) => m.ad).toSet(), {'Bir', 'Araya giren'});
  });
}
