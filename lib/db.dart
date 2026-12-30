import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'gunluk.dart';

/// Masaüstü ofis ağı için kayıt değişikliklerini izleyen kanca. Telefonda hiç kurulmaz (null).
abstract class DbKanca {
  /// Yeni kaydın numarası (ofiste çakışmasın diye); null ise SQLite kendisi verir.
  int? yeniId(String tablo);

  /// Yazmadan önce: yetki ya da çakışma yoksa istisna atar.
  Future<void> once(String tablo, String islem, int? id, Map<String, Object?>? veri);

  /// Yazdıktan sonra: değişikliği kaydeder ve ofise iletir.
  Future<void> sonra(String tablo, String islem, int id);
}

/// Yerel SQLite katmanı. Tüm veri kullanıcının cihazında tutulur.
class Db {
  Db._(this.db, this.path);

  /// Yalnızca Windows ofis ağında kurulur; telefonda null kalır ve hiçbir şey değişmez.
  DbKanca? kanca;

  static const _randevuTablosu = '''
CREATE TABLE randevu(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  tur TEXT, baslik TEXT, baslangic TEXT NOT NULL, sure_dk INTEGER,
  musteri_id INTEGER, mulk_id INTEGER, yer TEXT, notlar TEXT, yapildi INTEGER,
  hatirlat_dk INTEGER, ilgi TEXT DEFAULT '', geri_not TEXT DEFAULT ''
)''';

  static const kiraTablosu = '''
CREATE TABLE kira(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  mulk_id INTEGER, musteri_id INTEGER, kiraci_ad TEXT, kiraci_tel TEXT, aylik REAL,
  odeme_gunu INTEGER, depozito REAL, baslangic TEXT, bitis TEXT, notlar TEXT, odenenler TEXT DEFAULT '[]'
)''';

  /// Sık sorgulanan sütunlar için indeksler. `IF NOT EXISTS` olduğundan her açılışta güvenle
  /// çalışır; şema sürümünü değiştirmez, eski veriyi etkilemez.
  static const indeksler = {
    'idx_mulk_durum': 'mulk(durum)',
    'idx_talep_musteri': 'talep(musteri_id)',
    'idx_aktivite_musteri': 'aktivite(musteri_id)',
    'idx_aktivite_mulk': 'aktivite(mulk_id)',
    'idx_hatirlatici_zaman': 'hatirlatici(zaman)',
    'idx_randevu_baslangic': 'randevu(baslangic)',
    'idx_emsal_mulk': 'emsal(mulk_id)',
    'idx_degerleme_mulk': 'degerleme(mulk_id)',
  };

  static Future<void> _indeksler(Database db) async {
    for (final e in indeksler.entries) {
      await db.execute('CREATE INDEX IF NOT EXISTS ${e.key} ON ${e.value}');
    }
  }

  /// Veritabanı düzeninin sürümü.
  static const surum = 11;

  final Database db;
  final String path;

  static Future<Db> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), 'emlak.db');
    final d = await Gunluk.vtFabrikasi(databaseFactory).openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
      version: surum,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE mulk ADD COLUMN kapanis_fiyat REAL');
          await db.execute('ALTER TABLE mulk ADD COLUMN kapanis_tarih TEXT');
        }
        if (oldVersion < 3) {
          // Yeni şema zaten hatirlat_dk içerir; 8. sürüm adımı yalnızca 3+ sürümlerden gelenlere uygulanır.
          await db.execute(_randevuTablosu);
        }
        if (oldVersion < 4) {
          await db.execute("ALTER TABLE mulk ADD COLUMN sokak TEXT DEFAULT ''");
        }
        if (oldVersion < 5) {
          await db.execute("ALTER TABLE mulk ADD COLUMN fotolar TEXT DEFAULT '[]'");
        }
        if (oldVersion >= 3 && oldVersion < 8) {
          // 3. sürümden beri var olan randevu tablosuna randevu başına hatırlatma süresi eklenir.
          await db.execute('ALTER TABLE randevu ADD COLUMN hatirlat_dk INTEGER');
        }
        if (oldVersion < 7) {
          await db.execute("ALTER TABLE mulk ADD COLUMN videolar TEXT DEFAULT '[]'");
          // 6. sürümde tek video tutuluyordu; varsa "genel" videosu olarak taşınır.
          if (oldVersion == 6) {
            await db.execute(
                "UPDATE mulk SET videolar = '[{\"ad\":\"' || video || '\",\"tur\":\"genel\"}]' "
                "WHERE video IS NOT NULL AND video != ''");
          }
        }
        if (oldVersion < 9) {
          // Müşteriye özel sunum dili ve döviz (yabancı alıcı). Boş = varsayılan.
          await db.execute("ALTER TABLE musteri ADD COLUMN dil TEXT DEFAULT ''");
          await db.execute("ALTER TABLE musteri ADD COLUMN doviz TEXT DEFAULT ''");
        }
        if (oldVersion < 10) {
          // Komisyon tahsilatı ve gösterim geri bildirimi.
          await db.execute('ALTER TABLE mulk ADD COLUMN komisyon_anlasma REAL');
          await db.execute('ALTER TABLE mulk ADD COLUMN komisyon_tahsil REAL DEFAULT 0');
          await db.execute('ALTER TABLE mulk ADD COLUMN komisyon_vade TEXT');
          // 3. sürümden önce gelenlerde randevu tablosu yeni şemayla kurulduğu için sütunlar zaten var.
          if (oldVersion >= 3) {
            await db.execute("ALTER TABLE randevu ADD COLUMN ilgi TEXT DEFAULT ''");
            await db.execute("ALTER TABLE randevu ADD COLUMN geri_not TEXT DEFAULT ''");
          }
        }
        if (oldVersion < 11) {
          // Kira takibi.
          await db.execute(kiraTablosu);
        }
      },
      onOpen: _indeksler,
      onCreate: (db, version) async {
        await db.execute('''
CREATE TABLE mulk(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  baslik TEXT NOT NULL,
  tur TEXT, islem TEXT, il TEXT, ilce TEXT, mahalle TEXT, ada TEXT, parsel TEXT,
  enlem REAL, boylam REAL, m2 REAL, oda INTEGER, kat INTEGER, toplam_kat INTEGER,
  bina_yasi INTEGER, asansor INTEGER, otopark INTEGER, fiyat REAL, durum TEXT,
  yetki_bitis TEXT, sahip_musteri_id INTEGER, notlar TEXT, olusturma TEXT,
  kapanis_fiyat REAL, kapanis_tarih TEXT, sokak TEXT DEFAULT '', fotolar TEXT DEFAULT '[]', videolar TEXT DEFAULT '[]',
  komisyon_anlasma REAL, komisyon_tahsil REAL DEFAULT 0, komisyon_vade TEXT
)''');
        await db.execute('''
CREATE TABLE musteri(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  ad TEXT NOT NULL, telefon TEXT, tur TEXT, asama TEXT, kaynak TEXT,
  notlar TEXT, olusturma TEXT, dil TEXT DEFAULT '', doviz TEXT DEFAULT ''
)''');
        await db.execute('''
CREATE TABLE talep(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  musteri_id INTEGER NOT NULL, islem TEXT, butce_min REAL, butce_max REAL,
  ilce TEXT, oda_min INTEGER, m2_min REAL, notlar TEXT
)''');
        await db.execute('''
CREATE TABLE aktivite(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  musteri_id INTEGER, mulk_id INTEGER, tur TEXT, tarih TEXT, aciklama TEXT
)''');
        await db.execute('''
CREATE TABLE hatirlatici(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  musteri_id INTEGER, mulk_id INTEGER, zaman TEXT, metin TEXT, yapildi INTEGER
)''');
        await db.execute('''
CREATE TABLE emsal(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  mulk_id INTEGER, mesafe_km REAL, m2 REAL, fiyat REAL, bina_yasi INTEGER,
  kat INTEGER, toplam_kat INTEGER, asansor INTEGER, otopark INTEGER,
  gun_once INTEGER, tarih TEXT, kaynak TEXT
)''');
        await db.execute('''
CREATE TABLE degerleme(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  mulk_id INTEGER, tarih TEXT, alt REAL, orta REAL, ust REAL, guven INTEGER,
  aciklama TEXT
)''');
        await db.execute(_randevuTablosu);
        await db.execute(kiraTablosu);
        await db.execute('CREATE TABLE ayar(anahtar TEXT PRIMARY KEY, deger TEXT)');
      },
      ),
    );
    return Db._(d, dbPath);
  }

  Future<int> insert(String table, Map<String, Object?> values) async {
    final v = Map<String, Object?>.from(values)..remove('id');
    final k = kanca;
    if (k == null) return db.insert(table, v);
    await k.once(table, 'ekle', null, v);
    final yeni = k.yeniId(table);
    if (yeni != null) v['id'] = yeni;
    final id = await db.insert(table, v);
    await k.sonra(table, 'ekle', id);
    return id;
  }

  Future<void> update(String table, int id, Map<String, Object?> values) async {
    final v = Map<String, Object?>.from(values)..remove('id');
    await kanca?.once(table, 'guncelle', id, v);
    await db.update(table, v, where: 'id = ?', whereArgs: [id]);
    await kanca?.sonra(table, 'guncelle', id);
  }

  Future<void> delete(String table, int id) async {
    await kanca?.once(table, 'sil', id, null);
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
    await kanca?.sonra(table, 'sil', id);
  }

  /// Ofis ağında, toplu silmede etkilenen bağlı kayıtları önceden toplar.
  Future<List<(String, String, int)>> _bagliKayitlar(String alan, int id, List<String> silinen, List<String> guncellenen) async {
    final l = <(String, String, int)>[];
    for (final t in silinen) {
      for (final r in await db.query(t, columns: ['id'], where: '$alan = ?', whereArgs: [id])) {
        l.add((t, 'sil', r['id'] as int));
      }
    }
    for (final t in guncellenen) {
      final a = t == 'mulk' ? 'sahip_musteri_id' : alan;
      for (final r in await db.query(t, columns: ['id'], where: '$a = ?', whereArgs: [id])) {
        l.add((t, 'guncelle', r['id'] as int));
      }
    }
    return l;
  }

  Future<List<Map<String, Object?>>> all(String table,
      {String? where, List<Object?>? args, String? orderBy}) {
    return db.query(table, where: where, whereArgs: args, orderBy: orderBy);
  }

  /// Mülkü ve ona bağlı kayıtları tek işlemde siler; yarıda kesilirse hiçbiri silinmez.
  /// Randevular silinmez, yalnızca mülk bağı kaldırılır.
  Future<void> mulkuSil(int id) async {
    final k = kanca;
    final bagli = k == null
        ? const <(String, String, int)>[]
        : await _bagliKayitlar('mulk_id', id, ['degerleme', 'emsal', 'hatirlatici', 'aktivite', 'kira'], ['randevu']);
    await k?.once('mulk', 'sil', id, null);
    await db.transaction((t) async {
      await t.delete('mulk', where: 'id = ?', whereArgs: [id]);
      for (final tablo in ['degerleme', 'emsal', 'hatirlatici', 'aktivite', 'kira']) {
        await t.delete(tablo, where: 'mulk_id = ?', whereArgs: [id]);
      }
      await t.update('randevu', {'mulk_id': null}, where: 'mulk_id = ?', whereArgs: [id]);
    });
    if (k != null) {
      await k.sonra('mulk', 'sil', id);
      for (final b in bagli) {
        await k.sonra(b.$1, b.$2, b.$3);
      }
    }
  }

  /// Müşteriyi ve ona bağlı kayıtları tek işlemde siler. Mülk sahipliği ve randevu bağı kaldırılır.
  Future<void> musteriyiSil(int id) async {
    final k = kanca;
    final bagli = k == null
        ? const <(String, String, int)>[]
        : await _bagliKayitlar('musteri_id', id, ['talep', 'aktivite', 'hatirlatici'], ['mulk', 'randevu', 'kira']);
    await k?.once('musteri', 'sil', id, null);
    await db.transaction((t) async {
      await t.delete('musteri', where: 'id = ?', whereArgs: [id]);
      for (final tablo in ['talep', 'aktivite', 'hatirlatici']) {
        await t.delete(tablo, where: 'musteri_id = ?', whereArgs: [id]);
      }
      await t.update('mulk', {'sahip_musteri_id': null},
          where: 'sahip_musteri_id = ?', whereArgs: [id]);
      await t.update('randevu', {'musteri_id': null},
          where: 'musteri_id = ?', whereArgs: [id]);
      await t.update('kira', {'musteri_id': null}, where: 'musteri_id = ?', whereArgs: [id]);
    });
    if (k != null) {
      await k.sonra('musteri', 'sil', id);
      for (final b in bagli) {
        await k.sonra(b.$1, b.$2, b.$3);
      }
    }
  }

  Future<Map<String, String>> readSettings() async {
    final rows = await db.query('ayar');
    return {
      for (final r in rows) r['anahtar'] as String: (r['deger'] as String?) ?? ''
    };
  }

  Future<void> writeSetting(String key, String value) async {
    await db.insert('ayar', {'anahtar': key, 'deger': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> countSince(String table, String dateColumn, DateTime since) async {
    final r = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM $table WHERE $dateColumn >= ?',
        [since.toIso8601String()]);
    return (r.first['c'] as int?) ?? 0;
  }
}
