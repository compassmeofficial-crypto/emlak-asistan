// Ofise katılırken yerel kayıtlar ancak yedek yazılıp geri açılarak doğrulandıktan sonra silinir.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:emlak_asistan/yedek.dart';
import 'package:emlak_asistan/yedek_sifre.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok, ofis;
  late AppState s;
  late HttpServer sunucu;
  late TelSertifika kimlik;
  final m = AgMotor.ornek;

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    YedekSifre.testGizli = 'deneme';
    kok = await Directory.systemTemp.createTemp('katilma_');
    for (final a in ['belge', 'gecici']) {
      await Directory(p.join(kok.path, a)).create();
    }
    ofis = Directory(p.join(kok.path, 'ofis'));
    m.kokKlasor = ofis;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (c) async => p.join(kok.path, c.method == 'getTemporaryDirectory' ? 'gecici' : 'belge'),
    );
    s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
    await s.load();
    await s.setPro(true);
    await m.hazirla(s);
    kimlik = TelSertifika.uret();
    sunucu = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, kimlik.sunucu());
    sunucu.listen((r) async {
      if (r.uri.path == '/giris') {
        r.response.write(jsonEncode({'token': 'gizli-token', 'kullanici': 'k', 'aralik': 1, 'ofisId': 'o1'}));
      } else {
        r.response.statusCode = 404;
      }
      await r.response.close();
    });
  });

  tearDown(() async {
    m.testYedekYazildi = null;
    await m.sifirla();
    m.kokKlasor = null;
    YedekSifre.testGizli = null;
    await sunucu.close(force: true);
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  Future<void> kayitEkle() async {
    final c = Musteri(ad: 'Örnek Müşteri', telefon: '00000000001');
    await s.saveMusteri(c);
    await s.saveMulk(Mulk(baslik: 'Örnek Daire', fiyat: 1));
    await s.saveRandevu(Randevu(baslangic: DateTime(2027, 1, 10, 15), musteriId: c.id));
  }

  Future<String?> katil() => m.baglan('127.0.0.1:${sunucu.port}', 'k', 's', iz: kimlik.iz);

  List<File> yedekler() {
    final d = Directory(p.join(ofis.path, 'katilmadan_once_yedek'));
    return d.existsSync() ? d.listSync(recursive: true).whereType<File>().toList() : [];
  }

  Future<void> dokunulmadi() async {
    expect((s.musteriler.length, s.mulkler.length, s.randevular.length), (1, 1, 1));
    for (final t in ['musteri', 'mulk', 'randevu']) {
      expect(await s.db.all(t), hasLength(1), reason: t);
    }
    expect(s.ayar['ag_mod'], isNot('bagli'));
    expect(s.ayar['ag_token'] ?? '', isEmpty);
    expect(Directory(p.join(kok.path, 'gecici')).listSync(), isEmpty, reason: 'geçici dosya kalmamalı');
  }

  test('yedek doğrulanınca katılır; yedek geri açılır, kopyada tüm tablolar durur, oturum bilgisi durmaz', () async {
    await kayitEkle();
    await s.setAyar('ag_sifre_ozet', 'eski-ozet');
    await s.db.db.insert('ag_mesaj', await _ornekSatir(s.db.db, 'ag_mesaj'));
    expect(await katil(), isNull);
    expect(s.musteriler, isEmpty);
    expect(s.ayar['ag_mod'], 'bagli');

    final o = await Yedek.ac(yedekler().singleWhere((f) => f.path.endsWith('.compass')));
    expect((o.mulk, o.musteri), (1, 1));
    await o.temizle();
    final kopyaDosya = yedekler().singleWhere((f) => f.path.endsWith('.db'));
    final k = await openDatabase(kopyaDosya.path);
    expect(await k.query('ag_mesaj'), hasLength(1));
    expect(await k.query('ayar'), isEmpty);
    await k.close();
    expect(latin1.decode(kopyaDosya.readAsBytesSync()).contains('eski-ozet'), isFalse);
  });

  test('yalnızca randevu varsa da önce yedeklenir', () async {
    await s.saveRandevu(Randevu(baslangic: DateTime(2027, 1, 10, 15)));
    expect(await katil(), isNull);
    expect(yedekler(), hasLength(2));
  });

  test('eşleşmiş telefona silme gitmez: eşitleme geçmişi silinir, anahtar değişir', () async {
    await kayitEkle();
    await s.setAyar('tel_anahtar', 'eski-anahtar');
    final e = TelEsitleyici(s.db);
    await e.kur();
    final l = await e.bekleyenler('telefon');
    await e.onayla('telefon', [for (final d in l) (uuid: d.uuid, ozet: d.ozet)]);
    expect(await katil(), isNull);
    expect(m.telefonAyrildi, isTrue);
    expect(s.ayar['tel_anahtar'], allOf(isNot('eski-anahtar'), hasLength(32)));
    expect((await e.bekleyenler('telefon')).where((d) => d.sil), isEmpty);
  });

  test('boş bilgisayar yedeksiz katılır', () async {
    expect(await katil(), isNull);
    expect(yedekler(), isEmpty);
  });

  test('yedek klasörü açılamıyorsa hiçbir şey silinmez, sonra yeniden denenir', () async {
    await kayitEkle();
    ofis.parent.createSync();
    File(ofis.path).writeAsStringSync('klasör değil');
    expect(await katil(), 'yedek');
    await dokunulmadi();
    File(ofis.path).deleteSync();
    expect(await katil(), isNull);
    expect(yedekler(), hasLength(2));
  });

  test('disk dolarsa hiçbir şey silinmez, yarım yedek kalmaz', () async {
    await kayitEkle();
    m.testYedekYazildi = (_) => throw const FileSystemException('dolu', '', OSError('', 112));
    expect(await katil(), 'yedek');
    await dokunulmadi();
    expect(yedekler(), isEmpty);
  });

  test('yarım ya da bozuk yazılmış dosyada hiçbir şey silinmez', () async {
    await kayitEkle();
    for (final boz in <void Function(File)>[
      (f) => f.writeAsBytesSync(f.readAsBytesSync().sublist(0, f.lengthSync() ~/ 2)),
      (f) => f.writeAsBytesSync(f.readAsBytesSync()..[f.lengthSync() ~/ 2] ^= 1),
      (f) => f.writeAsBytesSync(const []),
      (f) => f.deleteSync(),
      (f) => File(p.join(f.parent.path, 'kayitlar.db')).writeAsBytesSync(List.filled(4096, 7)),
      (f) => File(p.join(f.parent.path, 'kayitlar.db')).deleteSync(),
    ]) {
      m.testYedekYazildi = (f) async => boz(f);
      expect(await katil(), 'yedek');
      await dokunulmadi();
      expect(yedekler(), isEmpty);
    }
  });

  test('yedekten sonra kayıt değişirse silinmez', () async {
    await kayitEkle();
    m.testYedekYazildi = (_) async {
      await s.db.db.update('musteri', {'ad': 'Sonradan değişti'});
    };
    expect(await katil(), 'yedek');
    await dokunulmadi();
    expect((await s.db.all('musteri')).single['ad'], 'Sonradan değişti');
  });

  // Gerçek dolu disk: KUCUK_DISK küçük bir bölümü gösteriyorsa çalışır.
  final kucuk = Platform.environment['KUCUK_DISK'];
  test('gerçekten dolan diskte hiçbir şey silinmez', () async {
    await kayitEkle();
    m.kokKlasor = Directory(kucuk!);
    expect(await katil(), 'yedek');
    await dokunulmadi();
  }, skip: kucuk == null);
}

/// Zorunlu sütunları uydurma değerlerle dolu bir satır.
Future<Map<String, Object?>> _ornekSatir(Database d, String tablo) async => {
  for (final k in await d.rawQuery('PRAGMA table_info($tablo)'))
    if (k['pk'] == 0 || !'${k['type']}'.toUpperCase().contains('INT'))
      k['name'] as String: '${k['type']}'.toUpperCase().contains('INT') ? 1 : 'x',
};
