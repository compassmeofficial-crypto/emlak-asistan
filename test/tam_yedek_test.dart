// Ofisin tam yedeği: her şey yedeğe girer, geri yüklenince ofis o ana döner; telefon ve bağlı bilgisayar ayrı düşmez.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/prim.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/masaustu/tam_yedek.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/yedek_sifre.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  final acik = <(AgMotor, AppState)>[];

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('tam_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (c) async {
        final d = Directory(p.join(kok.path, c.method));
        await d.create(recursive: true);
        return d.path;
      },
    );
    FotoDeposu.klasoruUnut();
    YedekSifre.testGizli = null;
  });
  tearDown(() async {
    YedekSifre.testGizli = null;
    for (final (m, _) in acik) {
      await m.sifirla();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    for (final (_, s) in acik) {
      await s.db.db.close();
    }
    acik.clear();
    await kok.delete(recursive: true);
  });

  Future<(AgMotor, AppState)> bilgisayar(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, '$ad.db')));
    await s.load();
    await s.setPro(true);
    final m = AgMotor()..kokKlasor = Directory(p.join(kok.path, ad));
    await m.hazirla(s);
    acik.add((m, s));
    return (m, s);
  }

  Future<(AgMotor, AppState)> ana([String ad = 'ana']) async {
    final (m, s) = await bilgisayar(ad);
    await s.setAyar('giris_kullanici', 'patron');
    await Giris.sifreKaydet(s, 'ORNEK-PAROLA');
    await s.setAyar('ag_port', '0');
    await m.anaKur();
    return (m, s);
  }

  Future<void> bekle(bool Function() f) async {
    for (var i = 0; i < 120 && !f(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(f(), isTrue);
  }

  /// Fotoğraflı mülk, müşteri, danışman ve prim olan küçük bir ofis.
  Future<void> doldur(AgMotor m, AppState s) async {
    expect(await m.kullaniciEkle('ayse', 'Örnek Ayşe', 'GIZLI-SIFRE', 'danisman'), isNull);
    await File(p.join((await FotoDeposu.klasor()).path, 'ev.jpg')).writeAsBytes(List.filled(5000, 7));
    await File(p.join((await m.dosyaKlasoru()).path, 'sozlesme')).writeAsString('örnek belge');
    await s.saveMusteri(Musteri(ad: 'Örnek Sahip', tur: 'satici'));
    await s.saveMulk(
      Mulk(
        baslik: 'Deniz manzaralı',
        fiyat: 10,
        sahipMusteriId: s.musteriler.single.id,
        fotolar: [const MedyaKaydi('ev.jpg', 'dis'), const MedyaKaydi('kayip.jpg', 'dis')],
      ),
    );
    await m.primOraniKaydet('ayse', const PrimOrani(40));
  }

  for (final gizli in [null, 'deneme-anahtari']) {
    test('başka bilgisayara geri yüklenince ofis aynen gelir (${gizli == null ? 'düz' : 'şifreli'})', () async {
      YedekSifre.testGizli = gizli;
      final (m, s) = await ana();
      await doldur(m, s);
      final y = await m.yedekle();
      expect((y.mulk, y.musteri, y.foto, y.eksik, y.tur), (1, 1, 1, 1, 'elle'));
      expect((await m.yedekler()).single.mulk, 1);
      if (gizli != null) {
        expect(String.fromCharCodes(await y.dosya.readAsBytes()).contains('Deniz manzaral'), isFalse);
      }

      final (m2, s2) = await bilgisayar('yeni');
      await s2.setAyar('ag_port', '0');
      final foto = File(p.join((await FotoDeposu.klasor()).path, 'ev.jpg'));
      await foto.delete();
      final a = await TamYedek.ac(y.dosya);
      expect(a.parola(s2, 'YANLIS'), isNull);
      expect(a.parola(s2, 'ORNEK-PAROLA'), 'yedek');
      await m2.geriYukle(a);
      await a.temizle();

      expect(s2.mulkler.single.id, s.mulkler.single.id);
      expect(s2.mulkler.single.sahipMusteriId, s2.musteriler.single.id);
      expect(await foto.length(), 5000);
      expect(await File(p.join((await m2.dosyaKlasoru()).path, 'sozlesme')).readAsString(), 'örnek belge');
      expect(
        [for (final k in await m2.kullanicilar()) '${k['kullanici']}:${k['rol']}'],
        ['patron:yonetici', 'ayse:danisman'],
      );
      expect(m2.primOranlari['ayse']!.oran.oran, 40);
      expect(m2.ofisAd, m.ofisAd);
      expect(s2.ayar['ag_ofis_id'], s.ayar['ag_ofis_id']);
      expect(m2.olusturan('mulk', s2.mulkler.single.id), 'patron');
      expect(Giris.sifreDogru(s2, 'ORNEK-PAROLA'), isTrue);
    });
  }

  test('geri yüklemek kayıtları çiftlemez, önceki hâl de yedeklenir, bugünkü parola kalabilir', () async {
    final (m, s) = await ana();
    await doldur(m, s);
    final y = await m.yedekle();
    await s.saveMulk(Mulk(baslik: 'Sonradan eklenen', fiyat: 5));
    await Giris.sifreKaydet(s, 'YENI-PAROLA');
    final eskiAnahtar = s.ayar['tel_anahtar'];
    for (var i = 0; i < 2; i++) {
      final a = await TamYedek.ac(y.dosya);
      expect(a.parola(s, 'YENI-PAROLA'), 'simdiki');
      await m.geriYukle(a, simdikiParola: true);
      await a.temizle();
      expect(s.mulkler, hasLength(1));
    }
    expect(Giris.sifreDogru(s, 'YENI-PAROLA'), isTrue);
    expect(s.ayar['tel_anahtar'], isNot(eskiAnahtar));
    final l = await m.yedekler();
    expect([for (final x in l) '${x.tur}:${x.mulk}'], ['geri:1', 'geri:2', 'elle:1']);
    // Yanlış yedek seçildiyse geri dönülür.
    final a = await TamYedek.ac(l[1].dosya);
    await m.geriYukle(a);
    await a.temizle();
    expect(s.mulkler, hasLength(2));
    // Silinen ve geri gelen kayıtlardan sonra yeni kayıt başkasının numarasını almaz.
    await s.saveMulk(Mulk(baslik: 'En yeni', fiyat: 1));
    expect(s.mulkler.map((x) => x.id).toSet(), hasLength(3));
  });

  test('bağlı bilgisayar geri yüklenen ofisi baştan alır, kendi kopyasını saklar', () async {
    final (m, s) = await ana();
    await doldur(m, s);
    final y = await m.yedekle();
    final (b, bs) = await bilgisayar('bagli');
    expect(await b.baglan('127.0.0.1:${m.sunucu!.port}', 'ayse', 'GIZLI-SIFRE', iz: m.sunucu!.kimlik.iz), isNull);
    await bekle(() => bs.mulkler.length == 1);
    await expectLater(TamYedek.olustur(bs, b, kok), throwsA(isA<TamYedekHata>()));
    await s.saveMulk(Mulk(baslik: 'Sonradan eklenen', fiyat: 5));
    await bekle(() => bs.mulkler.length == 2);

    await s.setAyar('ag_port', '${m.sunucu!.port}');
    final a = await TamYedek.ac(y.dosya);
    await m.geriYukle(a);
    await a.temizle();
    await bekle(() => bs.mulkler.length == 1);
    await bekle(() => b.bagli);
    expect(Directory(p.join(kok.path, 'bagli', 'yedekten_once')).listSync(), hasLength(1));
    // Sonraki değişiklikler olağan yoldan geçer, ofis yeniden baştan alınmaz.
    await s.saveMulk(Mulk(baslik: 'Yeni gelen', fiyat: 7));
    await bekle(() => bs.mulkler.length == 2);
    await bs.saveMulk(Mulk(baslik: 'Danışmandan', fiyat: 8));
    await bekle(() => s.mulkler.length == 3);
    expect(Directory(p.join(kok.path, 'bagli', 'yedekten_once')).listSync(), hasLength(1));
  });

  test('telefon yeniden eşleşince yedekten sonra eklediği kayıt geri gelir, eskiler çiftlenmez', () async {
    final (m, s) = await ana();
    await doldur(m, s);
    final telefon = await Db.open(path: p.join(kok.path, 'telefon.db'));
    final tel = TelEsitleyici(telefon), pc = TelEsitleyici(s.db);
    await tel.kur();
    await pc.kur();
    Future<void> esitle(String no) async {
      final pcden = await pc.bekleyenler('t$no'), telden = await tel.bekleyenler('p$no');
      final (pcye, tele) = TelEsitleyici.coz(telden, pcden);
      await pc.uygula('t$no', pcye);
      await tel.uygula('p$no', tele);
      await pc.onayla('t$no', [for (final d in tele) (uuid: d.uuid, ozet: d.ozet)]);
      await tel.onayla('p$no', [for (final d in pcye) (uuid: d.uuid, ozet: d.ozet)]);
      await s.load();
    }

    await esitle('1');
    final y = await m.yedekle();
    await telefon.insert('musteri', Musteri(ad: 'Telefondan', tur: 'alici').toMap());
    await esitle('1');
    expect(s.musteriler, hasLength(2));
    final a = await TamYedek.ac(y.dosya);
    await m.geriYukle(a);
    await a.temizle();
    expect(s.musteriler, hasLength(1));
    await esitle('2');
    expect(s.musteriler, hasLength(2));
    expect(s.mulkler, hasLength(1));
    expect(await telefon.all('musteri'), hasLength(2));
    await telefon.db.close();
  });

  test('bozuk, yarım ya da başka dosya açılmaz ve ofise dokunmaz', () async {
    YedekSifre.testGizli = 'deneme-anahtari';
    final (m, s) = await ana();
    await doldur(m, s);
    final y = await m.yedekle();
    final b = await y.dosya.readAsBytes();
    Future<String> kod(List<int> icerik) async {
      final f = File(p.join(kok.path, 'x.compassofis'));
      await f.writeAsBytes(icerik);
      try {
        await TamYedek.ac(f);
        return 'açıldı';
      } on TamYedekHata catch (e) {
        return e.kod;
      }
    }

    expect(await kod([1, 2, 3]), 'degil');
    expect(await kod(b.sublist(0, b.length - 100)), 'bozuk');
    expect(await kod([...b]..[b.length ~/ 2] ^= 1), 'bozuk');
    expect(await kod([...b]..[6] = 9), 'yeni');
    expect(await kod(b), 'açıldı');
    expect(s.mulkler, hasLength(1));
  });

  test('Belgeler yazmaya kapalıysa yedek programın klasörüne alınır', () async {
    final (m, s) = await ana();
    await doldur(m, s);
    final belgeler = Directory(p.join(kok.path, 'getApplicationDocumentsDirectory'))..createSync();
    File(p.join(belgeler.path, 'Compass Pro')).writeAsStringSync(''); // klasör açılamaz
    final y = await m.yedekle();
    expect(y.dosya.path, contains('getApplicationSupportDirectory'));
    expect(m.yedekHata, isNull);
    expect(await m.yedekler(), hasLength(1));
  });

  test('günde bir kez alınır, seçilen klasöre yazılamazsa uyarı kalır', () async {
    final (m, s) = await ana();
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 1, 23, 5)), isFalse); // boş ofis
    await doldur(m, s);
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 1, 9)), isTrue); // dünkü kaçmış
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 1, 22)), isFalse);
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 1, 23, 1)), isTrue);
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 2, 12)), isFalse);
    expect([for (final y in await m.yedekler()) y.tur], ['oto'], reason: 'bir günden bir yedek kalır');
    final engel = File(p.join(kok.path, 'engel'))..writeAsStringSync('');
    await s.setAyar('oto_yedek_klasor', p.join(engel.path, 'usb'));
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 2, 23, 1)), isFalse);
    expect(m.yedekHata, endsWith('|diger'));
    await s.setAyar('oto_yedek_klasor', '');
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 2, 23, 30)), isFalse); // saatte bir denenir
    expect(await m.otoYedekKontrol(simdi: DateTime(2026, 12, 3, 0, 5)), isTrue);
    expect(m.yedekHata, isNull);
  });

  test('30 günlük ve 12 aylık yedek kalır, elle alınan silinmez', () {
    final simdi = DateTime(2026, 12, 30, 23);
    OfisYedegi y(DateTime t, [String tur = 'oto']) =>
        OfisYedegi(File('$tur-$t'), 1, {'tarih': t.toIso8601String(), 'tur': tur});
    final l = [
      for (var i = 0; i < 800; i++) y(simdi.subtract(Duration(days: i))),
      y(simdi.subtract(const Duration(hours: 3))),
      y(DateTime(2020), 'elle'),
      for (var i = 0; i < 7; i++) y(DateTime(2026, 5, i + 1), 'geri'),
    ];
    final sil = TamYedek.fazlalar(l).toSet();
    final kalan = l.where((x) => !sil.contains(x)).toList();
    // 30 gün + (Ocak-Kasım: 11 ay; Kasım 30'u... Aralık günlüklerin içinde)
    expect(kalan.where((x) => x.tur == 'oto'), hasLength(41));
    expect(kalan.where((x) => x.tur == 'elle'), hasLength(1));
    expect(kalan.where((x) => x.tur == 'geri'), hasLength(5));
    expect(
      kalan.where((x) => x.tur == 'oto').map((x) => x.tarih).reduce((a, b) => a.isBefore(b) ? a : b),
      DateTime(2026, 1, 31, 23),
    );
  });

  test('bilgisayarın saati bir gün yanlış olunca eski yedekler silinmez', () {
    final l = [
      for (var i = 0; i < 20; i++) OfisYedegi(File('$i'), 1, {'tarih': '${DateTime(2026, 12, 20 - i)}', 'tur': 'oto'}),
      OfisYedegi(File('yanlis'), 1, {'tarih': '${DateTime(2032)}', 'tur': 'oto'}),
    ];
    expect(TamYedek.fazlalar(l), isEmpty);
  });

  test('sürüm değişince önce yedek alınır, sürüm dosyaya yazılır', () async {
    final (m, s) = await ana();
    await doldur(m, s);
    await m.surumKontrol('33.1');
    await m.surumKontrol('33.1');
    expect([for (final y in await m.yedekler()) y.tur], ['guncelleme']);
    expect(await File(p.join(kok.path, 'getApplicationSupportDirectory', 'surum.txt')).readAsString(), '33.1');
  });
}
