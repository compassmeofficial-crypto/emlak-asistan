// Gerçek SQLite (ffi) ile veritabanı yükseltme testleri: eski sürümlerden 8. sürüme
// geçişte tabloların, sütunların ve mevcut kayıtların korunduğu doğrulanır.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _v1Mulk = '''
CREATE TABLE mulk(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  baslik TEXT NOT NULL,
  tur TEXT, islem TEXT, il TEXT, ilce TEXT, mahalle TEXT, ada TEXT, parsel TEXT,
  enlem REAL, boylam REAL, m2 REAL, oda INTEGER, kat INTEGER, toplam_kat INTEGER,
  bina_yasi INTEGER, asansor INTEGER, otopark INTEGER, fiyat REAL, durum TEXT,
  yetki_bitis TEXT, sahip_musteri_id INTEGER, notlar TEXT, olusturma TEXT
)''';

const _digerTablolar = [
  '''CREATE TABLE musteri(id INTEGER PRIMARY KEY AUTOINCREMENT, ad TEXT NOT NULL, telefon TEXT,
     tur TEXT, asama TEXT, kaynak TEXT, notlar TEXT, olusturma TEXT)''',
  '''CREATE TABLE talep(id INTEGER PRIMARY KEY AUTOINCREMENT, musteri_id INTEGER NOT NULL, islem TEXT,
     butce_min REAL, butce_max REAL, ilce TEXT, oda_min INTEGER, m2_min REAL, notlar TEXT)''',
  '''CREATE TABLE aktivite(id INTEGER PRIMARY KEY AUTOINCREMENT, musteri_id INTEGER, mulk_id INTEGER,
     tur TEXT, tarih TEXT, aciklama TEXT)''',
  '''CREATE TABLE hatirlatici(id INTEGER PRIMARY KEY AUTOINCREMENT, musteri_id INTEGER, mulk_id INTEGER,
     zaman TEXT, metin TEXT, yapildi INTEGER)''',
  '''CREATE TABLE emsal(id INTEGER PRIMARY KEY AUTOINCREMENT, mulk_id INTEGER, mesafe_km REAL, m2 REAL,
     fiyat REAL, bina_yasi INTEGER, kat INTEGER, toplam_kat INTEGER, asansor INTEGER, otopark INTEGER,
     gun_once INTEGER, tarih TEXT, kaynak TEXT)''',
  '''CREATE TABLE degerleme(id INTEGER PRIMARY KEY AUTOINCREMENT, mulk_id INTEGER, tarih TEXT, alt REAL,
     orta REAL, ust REAL, guven INTEGER, aciklama TEXT)''',
  'CREATE TABLE ayar(anahtar TEXT PRIMARY KEY, deger TEXT)',
];

const _randevu = '''
CREATE TABLE randevu(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  tur TEXT, baslik TEXT, baslangic TEXT NOT NULL, sure_dk INTEGER,
  musteri_id INTEGER, mulk_id INTEGER, yer TEXT, notlar TEXT, yapildi INTEGER
)''';

/// Uygulamanın [surum]. sürümündeki şemayı (o sürümle ilk kurulmuş gibi) oluşturur.
Future<void> _eskiSema(Database db, int surum) async {
  await db.execute(_v1Mulk);
  for (final t in _digerTablolar) {
    await db.execute(t);
  }
  if (surum >= 2) {
    await db.execute('ALTER TABLE mulk ADD COLUMN kapanis_fiyat REAL');
    await db.execute('ALTER TABLE mulk ADD COLUMN kapanis_tarih TEXT');
  }
  if (surum >= 3) await db.execute(_randevu);
  if (surum >= 4) await db.execute("ALTER TABLE mulk ADD COLUMN sokak TEXT DEFAULT ''");
  if (surum >= 5) await db.execute("ALTER TABLE mulk ADD COLUMN fotolar TEXT DEFAULT '[]'");
  if (surum >= 6) await db.execute("ALTER TABLE mulk ADD COLUMN video TEXT DEFAULT ''");
}

Future<Set<String>> _sutunlar(Database db, String tablo) async =>
    {for (final r in await db.rawQuery('PRAGMA table_info($tablo)')) r['name'] as String};

void main() {
  late Directory gecici;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    gecici = await Directory.systemTemp.createTemp('db_yukseltme_');
  });

  tearDown(() async {
    if (await gecici.exists()) await gecici.delete(recursive: true);
  });

  test('boş kurulum 11. sürümü tüm tablo ve sütunlarla oluşturur', () async {
    final db = await Db.open(path: '${gecici.path}/yeni.db');
    expect(await db.db.getVersion(), 11);
    final mulk = await _sutunlar(db.db, 'mulk');
    expect(mulk, containsAll(['kapanis_fiyat', 'kapanis_tarih', 'sokak', 'fotolar', 'videolar']));
    for (final t in ['musteri', 'talep', 'aktivite', 'hatirlatici', 'emsal', 'degerleme', 'randevu', 'kira', 'ayar']) {
      expect(await _sutunlar(db.db, t), isNotEmpty, reason: t);
    }
    final id = await db.insert('mulk', Mulk(baslik: 'x').toMap());
    final m = Mulk.fromMap((await db.all('mulk', where: 'id = ?', args: [id])).single);
    expect(m.fotolar, isEmpty);
    expect(m.videolar, isEmpty);
    await db.db.close();
  });

  for (var surum = 1; surum <= 6; surum++) {
    test('$surum. sürümden 11. sürüme yükseltme kayıtları korur', () async {
      final yol = '${gecici.path}/v$surum.db';
      final eski = await databaseFactoryFfi.openDatabase(yol,
          options: OpenDatabaseOptions(version: surum, onCreate: (d, _) => _eskiSema(d, surum)));
      final musteriId = await eski.insert('musteri', {'ad': 'Ayşe Yılmaz', 'telefon': '05321112233'});
      final satir = <String, Object?>{
        'baslik': 'Kadıköy 2+1',
        'il': 'İstanbul',
        'ilce': 'Kadıköy',
        'm2': 90.0,
        'fiyat': 6500000.0,
        'durum': 'aktif',
        'sahip_musteri_id': musteriId,
        'olusturma': DateTime(2026, 5, 1).toIso8601String(),
      };
      if (surum >= 4) satir['sokak'] = 'Moda Caddesi';
      if (surum >= 5) satir['fotolar'] = '["eski_foto.jpg"]';
      if (surum >= 6) satir['video'] = 'video_123.mp4';
      final mulkId = await eski.insert('mulk', satir);
      await eski.insert('talep', {'musteri_id': musteriId, 'islem': 'satilik', 'ilce': 'Kadıköy'});
      if (surum >= 3) {
        await eski.insert('randevu', {'baslangic': DateTime(2026, 6, 1, 14).toIso8601String(), 'mulk_id': mulkId});
      }
      await eski.close();

      final db = await Db.open(path: yol);
      expect(await db.db.getVersion(), 11);
      expect(await _sutunlar(db.db, 'mulk'),
          containsAll(['kapanis_fiyat', 'kapanis_tarih', 'sokak', 'fotolar', 'videolar']));
      expect(await _sutunlar(db.db, 'randevu'), isNotEmpty);
      expect(await _sutunlar(db.db, 'randevu'), contains('hatirlat_dk'));
      expect(await _sutunlar(db.db, 'musteri'), containsAll(['dil', 'doviz']));
      expect(await _sutunlar(db.db, 'mulk'), containsAll(['komisyon_anlasma', 'komisyon_tahsil', 'komisyon_vade']));
      expect(await _sutunlar(db.db, 'randevu'), containsAll(['ilgi', 'geri_not']));
      expect(await _sutunlar(db.db, 'kira'), containsAll(['mulk_id', 'aylik', 'odenenler']));

      final m = Mulk.fromMap((await db.all('mulk')).single);
      expect(m.baslik, 'Kadıköy 2+1');
      expect(m.fiyat, 6500000);
      expect(m.sahipMusteriId, musteriId);
      expect(m.sokak, surum >= 4 ? 'Moda Caddesi' : '');
      expect(m.fotolar.map((f) => f.ad), surum >= 5 ? ['eski_foto.jpg'] : isEmpty);
      if (surum >= 5) expect(m.fotolar.single.tur, 'genel');
      if (surum == 6) {
        // 6. sürümdeki tek video "genel" video olarak taşınır.
        expect(m.videolar.map((v) => (v.ad, v.tur)), [('video_123.mp4', 'genel')]);
      } else {
        expect(m.videolar, isEmpty);
      }
      expect((await db.all('musteri')).single['ad'], 'Ayşe Yılmaz');
      expect(await db.all('talep'), hasLength(1));
      expect(await db.all('randevu'), hasLength(surum >= 3 ? 1 : 0));

      // Yükseltilmiş veritabanına yeni kayıt da yazılabilmeli.
      final yeni = Mulk(baslik: 'Yeni', fotolar: [const MedyaKaydi('a.jpg', 'ic')]);
      final yid = await db.insert('mulk', yeni.toMap());
      final okunan = Mulk.fromMap((await db.all('mulk', where: 'id = ?', args: [yid])).single);
      expect(jsonEncode(okunan.fotolar.map((f) => f.toMap()).toList()), '[{"ad":"a.jpg","tur":"ic"}]');
      await db.db.close();
    });
  }

  test('6. sürümde videosu boş olan mülkte video listesi boş kalır', () async {
    final yol = '${gecici.path}/v6bos.db';
    final eski = await databaseFactoryFfi.openDatabase(yol,
        options: OpenDatabaseOptions(version: 6, onCreate: (d, _) => _eskiSema(d, 6)));
    await eski.insert('mulk', {'baslik': 'Videosuz'});
    await eski.close();
    final db = await Db.open(path: yol);
    expect(Mulk.fromMap((await db.all('mulk')).single).videolar, isEmpty);
    await db.db.close();
  });

  test('aynı veritabanı ikinci kez açılınca bir şey bozulmaz', () async {
    final yol = '${gecici.path}/iki.db';
    final a = await Db.open(path: yol);
    await a.insert('mulk', Mulk(baslik: 'Bir').toMap());
    await a.db.close();
    final b = await Db.open(path: yol);
    expect(await b.all('mulk'), hasLength(1));
    await b.db.close();
  });
}
