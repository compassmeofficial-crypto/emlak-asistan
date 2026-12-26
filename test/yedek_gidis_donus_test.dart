// Yedek al -> geri yükle gidiş-dönüş testi: gerçek SQLite (ffi) ve gerçek dosyalarla.
// Kayıtlar, aralarındaki bağlar (müşteri-mülk-talep...), fotoğraf/video dosyaları ve
// kategorileri korunmalı; bozuk ya da kötü niyetli yedek hiçbir şey eklememeli.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/yedek.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late Directory kok;
late Directory belgeler;
late Directory geciciKlasor;
var _dbSayac = 0;

Future<AppState> yeniDurum() async {
  final db = await Db.open(path: p.join(kok.path, 'db${_dbSayac++}.db'));
  final s = AppState(db);
  await s.load();
  await s.setPro(true); // sınırlar bu testin konusu değil
  return s;
}

Future<String> fotoYaz(String ad, List<int> bayt) async {
  final d = await FotoDeposu.klasor();
  await File(p.join(d.path, ad)).writeAsBytes(bayt);
  return ad;
}

File zipYaz(String ad, Map<String, Object> dosyalar) {
  final a = Archive();
  dosyalar.forEach((yol, icerik) {
    final b = icerik is String ? utf8.encode(icerik) : icerik as List<int>;
    a.addFile(ArchiveFile(yol, b.length, b));
  });
  final f = File(p.join(kok.path, ad));
  f.writeAsBytesSync(ZipEncoder().encode(a)!);
  return f;
}

String gecerliBilgi({int surum = 1}) => jsonEncode({
      'uygulama': 'Compass Pro',
      'yedek_surumu': surum,
      'tarih': DateTime(2026, 12, 19).toIso8601String(),
    });

Future<Set<String>> medyaDosyalari() async =>
    {for (final e in (await FotoDeposu.klasor()).listSync()) p.basename(e.path)};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('yedek_test_');
    belgeler = await Directory(p.join(kok.path, 'belgeler')).create();
    geciciKlasor = await Directory(p.join(kok.path, 'gecici')).create();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => switch (call.method) {
        'getTemporaryDirectory' => geciciKlasor.path,
        'getApplicationDocumentsDirectory' => belgeler.path,
        'getApplicationSupportDirectory' => belgeler.path,
        _ => null,
      },
    );
  });

  tearDownAll(() async {
    if (await kok.exists()) await kok.delete(recursive: true);
  });

  test('tam gidiş-dönüş: kayıtlar, bağlar, dosyalar ve kategoriler korunur', () async {
    final a = await yeniDurum();
    await a.setAyar('ad', 'Mehmet Kaya');

    final ayse = Musteri(ad: 'Ayşe Alıcı', telefon: '05320000001');
    final veli = Musteri(ad: 'Veli Satıcı', telefon: '05320000002');
    await a.saveMusteri(ayse);
    await a.saveMusteri(veli);

    final fotoBayt1 = List<int>.generate(3000, (i) => i % 251);
    final fotoBayt2 = List<int>.generate(1500, (i) => (i * 7) % 256);
    final videoBayt = List<int>.generate(50000, (i) => (i * 13) % 256);
    final f1 = await fotoYaz('test_genel.jpg', fotoBayt1);
    final f2 = await fotoYaz('test_ic.jpg', fotoBayt2);
    final v1 = await fotoYaz('video_test_dis.mp4', videoBayt);

    final daire = Mulk(
      baslik: 'Moda 3+1 / "deniz manzaralı"',
      il: 'İstanbul',
      ilce: 'Kadıköy',
      m2: 140,
      fiyat: 12500000,
      sahipMusteriId: veli.id,
      fotolar: [MedyaKaydi(f1, 'genel'), MedyaKaydi(f2, 'ic')],
      videolar: [MedyaKaydi(v1, 'dis')],
    );
    final satilan = Mulk(baslik: 'Eski iş', durum: 'satildi', fiyat: 3000000);
    await a.saveMulk(daire);
    await a.saveMulk(satilan);

    await a.saveTalep(Talep(musteriId: ayse.id!, ilce: 'Kadıköy', butceMax: 13000000));
    await a.addAktivite(Aktivite(musteriId: ayse.id, mulkId: daire.id, tur: 'gosterim', not: 'Beğendi'));
    await a.saveHatirlatici(Hatirlatici(mulkId: daire.id, zaman: DateTime(2027, 1, 5), metin: 'Yetki yenile'));
    await a.saveHatirlatici(Hatirlatici(zaman: DateTime(2027, 1, 6), metin: 'Genel not'));
    await a.kaydetDegerleme(DegerlemeKaydi(mulkId: daire.id, alt: 11e6, orta: 12e6, ust: 13e6, guven: 70));
    await a.db.insert('emsal', {'mulk_id': daire.id, 'm2': 130.0, 'fiyat': 11000000.0, 'kaynak': 'test'});
    await a.saveRandevu(Randevu(baslangic: DateTime(2027, 1, 10, 15), musteriId: ayse.id, mulkId: daire.id));

    // --- Yedek al ---
    final sonuc = await Yedek.olustur(a);
    expect(sonuc.mulk, 2);
    expect(sonuc.musteri, 2);
    expect(sonuc.foto, 2);
    expect(sonuc.video, 1);
    expect(sonuc.eksik, 0);
    final zip = sonuc.dosya!;
    expect(await zip.length(), sonuc.boyut);

    // Zip baştan sona okunabilmeli (yarım yazılmış zip burada patlar) ve düzen doğru olmalı.
    final arsiv = ZipDecoder().decodeBytes(await zip.readAsBytes(), verify: true);
    final adlar = arsiv.files.where((f) => f.isFile).map((f) => f.name).toList();
    final kokAd = adlar.first.split('/').first;
    expect(kokAd, startsWith('CompassPro-yedek-'));
    String bul(String parca) => adlar.firstWhere((n) => n.contains(parca),
        orElse: () => fail('zip içinde yok: $parca\n${adlar.join('\n')}'));
    bul('/yedek.json');
    bul('/OKUBENI.txt');
    bul('/profil.json');
    bul('/ajanda/randevular.json');
    final mulkJson = bul('Moda 31 deniz manzaralı/mulk.json');
    expect(mulkJson, contains('/mulkler/0001 - '));
    bul('/mulkler/0002 - Eski iş/mulk.json');
    bul('/musteriler/0001 - Ayşe Alıcı/musteri.json');
    bul('/musteriler/0002 - Veli Satıcı/musteri.json');
    bul('/fotograflar/genel/$f1');
    bul('/fotograflar/ic-mekan/$f2');
    bul('/videolar/dis-mekan/$v1');
    final videoGirdi = arsiv.files.firstWhere((f) => f.name.endsWith('/videolar/dis-mekan/$v1'));
    expect(videoGirdi.content as List<int>, videoBayt);

    // --- Başka bir telefona geri yükle (numaralar kaysın diye önce başka kayıtlar var) ---
    final b = await yeniDurum();
    await b.saveMusteri(Musteri(ad: 'Önceden var'));
    await b.saveMusteri(Musteri(ad: 'Önceden var 2'));
    await b.saveMusteri(Musteri(ad: 'Önceden var 3'));
    await b.saveMulk(Mulk(baslik: 'Önceden var'));

    final onizleme = await Yedek.ac(zip);
    expect(onizleme.mulk, 2);
    expect(onizleme.musteri, 2);
    expect(onizleme.aktifMulk, 1);
    final gs = await Yedek.geriYukle(b, onizleme);
    await onizleme.temizle();
    expect(await onizleme.gecici.exists(), isFalse);
    expect((gs.mulk, gs.musteri, gs.foto, gs.video, gs.eksik), (2, 2, 2, 1, 0));

    expect(b.mulkler, hasLength(3));
    expect(b.musteriler, hasLength(5));
    final yAyse = b.musteriler.firstWhere((m) => m.ad == 'Ayşe Alıcı');
    final yVeli = b.musteriler.firstWhere((m) => m.ad == 'Veli Satıcı');
    expect(yAyse.id, isNot(ayse.id), reason: 'numaralar kaymalı ki eşleme gerçekten sınansın');
    final yDaire = b.mulkler.firstWhere((m) => m.baslik == daire.baslik);
    expect(yDaire.sahipMusteriId, yVeli.id);
    expect(yDaire.fiyat, 12500000);
    expect(yDaire.il, 'İstanbul');

    // Dosyalar yeni adla kopyalanmış, içerik ve kategori aynı.
    expect(yDaire.fotolar.map((f) => f.tur), ['genel', 'ic']);
    expect(yDaire.videolar.map((v) => v.tur), ['dis']);
    expect(yDaire.fotolar.first.ad, isNot(f1));
    expect(await (await FotoDeposu.dosya(yDaire.fotolar[0].ad)).readAsBytes(), fotoBayt1);
    expect(await (await FotoDeposu.dosya(yDaire.fotolar[1].ad)).readAsBytes(), fotoBayt2);
    expect(await (await FotoDeposu.dosya(yDaire.videolar[0].ad)).readAsBytes(), videoBayt);

    // Bağlı kayıtlar yeni numaralara bağlanmış.
    expect(b.taleplerOf(yAyse.id!), hasLength(1));
    final akt = await b.aktiviteOf(yAyse.id!);
    expect(akt.single.mulkId, yDaire.id);
    expect(akt.single.not, 'Beğendi');
    expect(b.hatirlaticilar.where((h) => h.mulkId == yDaire.id).single.metin, 'Yetki yenile');
    expect(b.hatirlaticilar.where((h) => h.metin == 'Genel not'), hasLength(1));
    expect((await b.degerlemelerOf(yDaire.id!)).single.orta, 12e6);
    expect(await b.db.all('emsal', where: 'mulk_id = ?', args: [yDaire.id]), hasLength(1));
    final r = b.randevular.single;
    expect((r.musteriId, r.mulkId), (yAyse.id, yDaire.id));
    expect(b.mulkler.firstWhere((m) => m.baslik == 'Eski iş').durum, 'satildi');

    // Profil boştu, yedekten dolduruldu.
    expect(b.adSoyad, 'Mehmet Kaya');
  });

  test('dolu profil yedekteki profille ezilmez', () async {
    final a = await yeniDurum();
    await a.setAyar('ad', 'Eski Ad');
    await a.saveMusteri(Musteri(ad: 'X'));
    final zip = (await Yedek.olustur(a)).dosya!;
    final b = await yeniDurum();
    await b.setAyar('ad', 'Güncel Ad');
    final o = await Yedek.ac(zip);
    await Yedek.geriYukle(b, o);
    await o.temizle();
    expect(b.adSoyad, 'Güncel Ad');
  });

  test('telefonda olmayan fotoğraf yedekte eksik sayılır, yedek yine alınır', () async {
    final a = await yeniDurum();
    await a.saveMulk(Mulk(baslik: 'Kayıp fotolu', fotolar: [const MedyaKaydi('hic_yok.jpg', 'genel')]));
    final s = await Yedek.olustur(a);
    expect(s.eksik, 1);
    expect(s.foto, 0);
    final b = await yeniDurum();
    final o = await Yedek.ac(s.dosya!);
    final g = await Yedek.geriYukle(b, o);
    await o.temizle();
    expect(g.eksik, 1);
    expect(b.mulkler.single.fotolar, isEmpty);
  });

  test('zip olmayan dosya anlaşılır hatayla reddedilir', () async {
    final f = File(p.join(kok.path, 'bozuk.zip'))..writeAsBytesSync(List.filled(500, 7));
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('başka bir zip (yedek.json yok) reddedilir', () async {
    final f = zipYaz('baska.zip', {'foto.jpg': 'xx', 'klasor/not.txt': 'merhaba'});
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('başka uygulamanın yedeği reddedilir', () async {
    final f = zipYaz('yabanci.zip', {'yedek.json': jsonEncode({'uygulama': 'Baska', 'yedek_surumu': 1})});
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('daha yeni sürümle alınmış yedek reddedilir', () async {
    final f = zipYaz('yeni_surum.zip', {'Y/yedek.json': gecerliBilgi(surum: yedekSurumu + 1)});
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('zip içinden dışarı dosya yazdırma denemesi (zip slip) etkisizdir', () async {
    final hedef = File(p.join(geciciKlasor.path, 'kacak.txt'));
    if (await hedef.exists()) await hedef.delete();
    final f = zipYaz('kotu.zip', {
      'Y/yedek.json': gecerliBilgi(),
      '../kacak.txt': 'dışarı',
      'Y/../../kacak.txt': 'dışarı',
      '/mutlak.txt': 'mutlak',
    });
    final o = await Yedek.ac(f);
    expect(await hedef.exists(), isFalse);
    expect(await File(p.join(kok.path, 'kacak.txt')).exists(), isFalse);
    expect(await File('/mutlak.txt').exists(), isFalse);
    expect(o.mulk, 0);
    await o.temizle();
  });

  test('bozuk kayıt olursa hiçbir şey eklenmez, kopyalanan dosyalar silinir', () async {
    final b = await yeniDurum();
    await b.saveMusteri(Musteri(ad: 'Mevcut'));
    final onceMedya = await medyaDosyalari();
    final f = zipYaz('yarim.zip', {
      'Y/yedek.json': gecerliBilgi(),
      'Y/musteriler/0001 - A/musteri.json': jsonEncode({'musteri': {'id': 1, 'ad': 'Yedekten A'}}),
      // Veritabanında olmayan bir sütun: ekleme hata verir.
      'Y/mulkler/0001 - B/mulk.json': jsonEncode({
        'mulk': {
          'id': 1,
          'baslik': 'B',
          'olmayan_sutun': 1,
          'fotolar': jsonEncode([{'ad': 'f.jpg', 'tur': 'genel'}]),
        }
      }),
      'Y/mulkler/0001 - B/fotograflar/genel/f.jpg': [1, 2, 3, 4],
    });
    final o = await Yedek.ac(f);
    await expectLater(Yedek.geriYukle(b, o), throwsA(anything));
    await o.temizle();
    await b.load();
    expect(b.musteriler.map((m) => m.ad), ['Mevcut'], reason: 'işlem geri alınmalı');
    expect(b.mulkler, isEmpty);
    expect(await medyaDosyalari(), onceMedya, reason: 'yetim dosya kalmamalı');
  });

  test('bozuk mulk.json önizlemede reddedilir', () async {
    final f = zipYaz('bozukjson.zip', {
      'Y/yedek.json': gecerliBilgi(),
      'Y/mulkler/0001 - B/mulk.json': '{bu json değil',
    });
    await expectLater(Yedek.ac(f), throwsA(isA<FormatException>()));
  });

  test('ücretsiz planda sınırı aşan yedek tamamen gelir; yeni ekleme durur, düzenleme sürer', () async {
    const mulk = AppState.freeMulkLimit + 3, musteri = AppState.freeMusteriLimit + 4;
    final a = await yeniDurum();
    for (var i = 0; i < mulk; i++) {
      await a.saveMulk(Mulk(baslik: 'M$i', fiyat: 1000.0 + i));
    }
    for (var i = 0; i < musteri; i++) {
      await a.saveMusteri(Musteri(ad: 'K$i'));
    }
    final zip = (await Yedek.olustur(a)).dosya!;
    final b = await yeniDurum();
    await b.setPro(false);
    final o = await Yedek.ac(zip);
    await Yedek.geriYukle(b, o);
    await o.temizle();
    expect(b.isPro, isFalse);
    expect(b.mulkler, hasLength(mulk));
    expect(b.musteriler, hasLength(musteri));
    expect(await b.saveMulk(Mulk(baslik: 'fazla')), isNotNull);
    expect(await b.saveMusteri(Musteri(ad: 'fazla')), isNotNull);
    expect(await b.saveMulk(b.mulkler.first..fiyat = 7), isNull);
    expect(await b.saveMusteri(b.musteriler.first..ad = 'değişti'), isNull);
    expect(b.mulkler, hasLength(mulk));
    expect(b.musteriler, hasLength(musteri));
  });

  test('ücretsiz müşteri sınırı yalnızca süren alıcı ve kiracıları sayar', () async {
    final a = await yeniDurum();
    await a.setPro(false);
    for (var i = 0; i < AppState.freeMusteriLimit + 5; i++) {
      expect(await a.saveMusteri(Musteri(ad: 'S$i', tur: 'satici')), isNull);
      expect(await a.saveMusteri(Musteri(ad: 'E$i', asama: i.isEven ? 'kapanis' : 'kayip')), isNull);
    }
    for (var i = 0; i < AppState.freeMusteriLimit; i++) {
      expect(await a.saveMusteri(Musteri(ad: 'A$i', tur: i.isEven ? 'alici' : 'kiraci')), isNull);
    }
    expect(await a.saveMusteri(Musteri(ad: 'fazla')), isNotNull);
    expect(await a.saveMusteri(Musteri(ad: 'fazla kiracı', tur: 'kiraci')), isNotNull);
    expect(await a.saveMusteri(Musteri(ad: 'satıcı hâlâ girer', tur: 'satici')), isNull);
    // Satıcı olarak girip alıcıya çevirmek sınırı aşırmaz.
    final satici = a.musteriler.firstWhere((m) => m.ad == 'S0');
    expect(await a.saveMusteri(Musteri.fromMap(satici.toMap())..tur = 'alici'), isNotNull);
    // Bir alıcının işi bitince yer açılır.
    await a.setAsama(a.musteriler.firstWhere((m) => m.ad == 'A0'), 'kapanis');
    expect(await a.saveMusteri(Musteri(ad: 'yeni alıcı')), isNull);
  });

  test('ücretsiz sınırlar: 10 portföy, 10 alıcı ve kiracı, ayda 3 değerleme', () {
    expect([AppState.freeMulkLimit, AppState.freeMusteriLimit, AppState.freeDegerleme], [10, 10, 3]);
  });
}
