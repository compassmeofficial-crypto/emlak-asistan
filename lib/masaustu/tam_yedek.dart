import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../app_state.dart';
import '../db.dart';
import '../foto.dart';
import '../gunluk.dart';
import '../main.dart' show kSurumNo;
import '../tel/tel_esitleyici.dart';
import '../yedek.dart' show yedekGuvenliYol;
import '../yedek_sifre.dart';
import 'ag/ag_depo.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart';
import 'giris.dart';

/// Tam yedekte bir sorun. [kod]: degil (başka dosya) | bozuk | yeni (daha yeni sürümün yedeği) | bagli
/// (ofise bağlı bilgisayarda geri yüklenmez).
class TamYedekHata implements Exception {
  const TamYedekHata(this.kod);
  final String kod;
  @override
  String toString() => 'TamYedekHata($kod)';
}

/// Klasördeki bir ofis yedeği. Bilgiler dosyanın başından okunur; yedeği açmak gerekmez.
class OfisYedegi {
  OfisYedegi(this.dosya, this.boyut, Map<String, Object?> j)
    : tarih = DateTime.tryParse('${j['tarih']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      tur = '${j['tur'] ?? 'elle'}',
      surum = '${j['surum'] ?? ''}',
      ofis = '${j['ofis'] ?? ''}',
      mulk = (j['mulk'] as num?)?.toInt() ?? 0,
      musteri = (j['musteri'] as num?)?.toInt() ?? 0,
      foto = (j['foto'] as num?)?.toInt() ?? 0,
      eksik = (j['eksik'] as num?)?.toInt() ?? 0;

  final File dosya;
  final int boyut, mulk, musteri, foto;

  /// Kaydı olup dosyası bulunamayan fotoğraf ve video sayısı.
  final int eksik;
  final DateTime tarih;

  /// oto | elle | geri (geri yüklemeden önce) | guncelleme
  final String tur;
  final String surum, ofis;
}

/// Açılmış yedek: geri yüklenmeden önce sahibinin parolası sorulur.
class AcikYedek {
  AcikYedek(this.klasor, this.bilgi, this.ayar);
  final Directory klasor;
  final OfisYedegi bilgi;
  final Map<String, String> ayar;

  String get vt => p.join(klasor.path, 'kayitlar.db');

  /// Parola yedeğin alındığı günkü paroladır ya da aynı ofisin bugünkü parolasıdır. Uymuyorsa null.
  /// simdiki: geri yüklenince bugünkü parola geçerli kalır.
  String? parola(AppState s, String sifre) {
    final ozet = ayar['giris_ozet'] ?? '';
    if (ozet.isEmpty) return Giris.kurulu(s) ? (Giris.sifreDogru(s, sifre) ? 'simdiki' : null) : 'yedek';
    if (Giris.ozet(sifre, ayar['giris_tuz'] ?? '') == ozet) return 'yedek';
    final ayniHesap =
        Giris.kurulu(s) &&
        s.ayar['giris_kullanici'] == ayar['giris_kullanici'] &&
        (s.ayar['ag_ofis_id'] ?? '') == (ayar['ag_ofis_id'] ?? '');
    return ayniHesap && Giris.sifreDogru(s, sifre) ? 'simdiki' : null;
  }

  Future<void> temizle() async {
    try {
      if (await klasor.exists()) await klasor.delete(recursive: true);
    } catch (_) {}
  }
}

/// Ofisin tamamının yedeği (yalnızca bilgisayar): veritabanının aynısı, fotoğraf ve videolar, ofis dosyaları.
/// Telefondaki yedekten ([Yedek]) farkı: kullanıcılar, yetkiler, kaydı kimin eklediği, komisyon, prim, mesajlar ve
/// ayarlar da içindedir; geri yüklenince kayıtlar eklenmez, ofis yedeğin alındığı ana döner.
///
/// Dosya: "CPOFIS" 1 \n | başlık uzunluğu (4 bayt) | başlık (JSON) | paket (zip; anahtar varsa şifreli)
class TamYedek {
  static const uzanti = 'compassofis';
  static const duzen = 1;
  static final _imza = Uint8List.fromList([...ascii.encode('CPOFIS'), duzen, 10]);

  /// Bu bilgisayara ait olduğu için yedekten alınmayan ayarlar.
  static const _yerelAyarlar = {
    'pro', 'ag_cihaz', 'ag_port', 'oto_yedek_klasor', 'oto_yedek_son', 'oto_yedek_hata', 'son_yedek', 'son_surum',
    'tam_alarm_soruldu', 'bildirim_izin_soruldu', //
  };
  static const _girisAyarlari = [
    'giris_kullanici',
    'giris_tuz',
    'giris_ozet',
    'giris_soru',
    'giris_cevap',
    'giris_tuz2',
  ];

  /// Geri yüklemeden sonra değişiklik sırası bu kadar atlar: bağlı bilgisayarlar farkı görüp ofisi baştan alır.
  static const siraAtlama = 1000000;

  // ---------------- Yedek alma ----------------

  static String _iki(int n) => n.toString().padLeft(2, '0');
  static String dosyaAdi(DateTime t) =>
      'CompassPro-ofis-${t.year}-${_iki(t.month)}-${_iki(t.day)}-${_iki(t.hour)}${_iki(t.minute)}${_iki(t.second)}.$uzanti';

  static bool _yarim(String ad) => ad.startsWith('.') || ad.endsWith('.geliyor') || ad.endsWith('.indiriliyor');

  /// Yedeği [hedef] klasörüne yazar, yazılanı geri açıp doğrular. Doğrulanmayan yedek bırakılmaz.
  static Future<OfisYedegi> olustur(
    AppState s,
    AgMotor ag,
    Directory hedef, {
    String tur = 'elle',
    DateTime? simdi,
  }) async {
    if (ag.bagliMod) throw const TamYedekHata('bagli');
    final t = simdi ?? DateTime.now();
    await hedef.create(recursive: true);
    final gecici = await (await getTemporaryDirectory()).createTemp('ofis_yedek_');
    // Aynı saniyede alınan iki yedek birbirinin üzerine yazmasın.
    var zaman = t;
    while (await File(p.join(hedef.path, dosyaAdi(zaman))).exists()) {
      zaman = zaman.add(const Duration(seconds: 1));
    }
    final sonHali = File(p.join(hedef.path, dosyaAdi(zaman)));
    final yarim = File('${sonHali.path}.yarim');
    try {
      final db = s.db.db;
      await agTablolariKur(db);
      // Telefonla ortak kayıt kimlikleri güncel olsun: geri yüklenince telefon kayıtları tanır, çiftlemez.
      final tel = TelEsitleyici(s.db);
      await tel.kur();
      await tel.tara();
      final vt = p.join(gecici.path, 'kayitlar.db');
      await db.execute('VACUUM INTO ?', [vt]);

      final foto = await FotoDeposu.klasor();
      final medya = <String>{}, resim = <String>{};
      for (final r in await db.query('mulk', columns: ['fotolar', 'videolar'])) {
        final f = AgDepo.medyaAdlari(r['fotolar']);
        resim.addAll(f);
        medya.addAll([...f, ...AgDepo.medyaAdlari(r['videolar'])]);
      }
      final girdiler = <(String, String)>[(vt, 'kayitlar.db')];
      final bulunan = <String>{};
      Future<void> ekle(Directory d, String alt) async {
        if (!await d.exists()) return;
        await for (final f in d.list()) {
          final ad = p.basename(f.path);
          if (f is! File || _yarim(ad)) continue;
          if (alt == 'mulk_foto') bulunan.add(ad);
          girdiler.add((f.path, '$alt/$ad'));
        }
      }

      await ekle(foto, 'mulk_foto');
      await ekle(await ag.dosyaKlasoru(), 'dosyalar');

      Future<int> say(String tablo) async =>
          Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $tablo')) ?? 0;
      final bilgi = <String, Object?>{
        'tarih': t.toIso8601String(),
        'tur': tur,
        'surum': kSurumNo,
        'ofis': s.ofis.isNotEmpty ? s.ofis : (s.ayar['ag_ofis_ad'] ?? ''),
        'mulk': await say('mulk'),
        'musteri': await say('musteri'),
        'foto': resim.intersection(bulunan).length,
        'eksik': medya.difference(bulunan).length,
        'dosya': girdiler.length,
      };
      final zip = p.join(gecici.path, 'paket.zip');
      final gizli = YedekSifre.testGizli;
      await Isolate.run(() => _paketle(girdiler, jsonEncode(bilgi), zip, yarim.path, gizli));

      final acik = await _ac(yarim, yalnizVt: true);
      try {
        await _vtDogrula(acik.vt, bilgi);
      } finally {
        await acik.temizle();
      }
      await yarim.rename(sonHali.path);
      Gunluk.yaz('YEDEK alındı ($tur) ${bilgi['mulk']} mülk, ${bilgi['musteri']} müşteri, ${girdiler.length} dosya');
      return OfisYedegi(sonHali, await sonHali.length(), bilgi);
    } catch (e) {
      Gunluk.yaz('YEDEK alınamadı ($tur) HATA $e');
      rethrow;
    } finally {
      try {
        if (await yarim.exists()) await yarim.delete();
      } catch (_) {}
      try {
        await gecici.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<void> _paketle(
    List<(String, String)> girdiler,
    String bilgi,
    String zip,
    String hedef,
    String? gizli,
  ) async {
    YedekSifre.testGizli = gizli;
    final enc = ZipFileEncoder()..create(zip);
    final b = utf8.encode(bilgi);
    enc.addArchiveFile(ArchiveFile('ofis.json', b.length, b));
    for (final (yol, ad) in girdiler) {
      await enc.addFile(File(yol), ad, 0);
    }
    await enc.close();
    var paket = File(zip);
    if (YedekSifre.anahtarVar) {
      final sifreli = File('$zip.sifreli');
      await YedekSifre.sifrele(paket, sifreli);
      await paket.delete();
      paket = sifreli;
    }
    final yaz = File(hedef).openWrite();
    yaz.add(_imza);
    yaz.add((ByteData(4)..setUint32(0, b.length)).buffer.asUint8List());
    yaz.add(b);
    await yaz.addStream(paket.openRead());
    await yaz.flush();
    await yaz.close();
    await paket.delete();
  }

  // ---------------- Okuma ----------------

  /// Dosyanın başındaki bilgi; ofis yedeği değilse null.
  static Future<OfisYedegi?> bilgi(File f) async {
    final b = await _baslik(f);
    return b == null ? null : OfisYedegi(f, await f.length(), b.$1);
  }

  static Future<(Map<String, Object?>, int)?> _baslik(File f) async {
    try {
      final o = await f.open();
      try {
        final bas = await o.read(12);
        if (bas.length < 12 || !listEquals(bas.sublist(0, 6), _imza.sublist(0, 6))) return null;
        final n = ByteData.sublistView(Uint8List.fromList(bas), 8).getUint32(0);
        if (n > 1 << 20) return null;
        final j = jsonDecode(utf8.decode(await o.read(n))) as Map<String, dynamic>;
        return ({...j, 'duzen': bas[6]}, 12 + n);
      } finally {
        await o.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// Klasörlerdeki ofis yedekleri, en yenisi başta.
  static Future<List<OfisYedegi>> liste(Iterable<Directory> klasorler) async {
    final l = <String, OfisYedegi>{};
    for (final d in klasorler) {
      try {
        if (!await d.exists()) continue;
        await for (final f in d.list()) {
          if (f is! File || !f.path.toLowerCase().endsWith('.$uzanti')) continue;
          final y = await bilgi(f);
          if (y != null) l.putIfAbsent(p.basename(f.path), () => y);
        }
      } catch (e) {
        Gunluk.yaz('YEDEK klasörü okunamadı ${d.path} HATA $e');
      }
    }
    return l.values.toList()..sort((a, b) => b.tarih.compareTo(a.tarih));
  }

  /// Yedeği geçici klasöre açar ve sağlamlığını denetler.
  static Future<AcikYedek> ac(File f) async {
    final a = await _ac(f);
    try {
      await _vtDogrula(a.vt, null);
      return a;
    } catch (_) {
      await a.temizle();
      rethrow;
    }
  }

  static Future<AcikYedek> _ac(File f, {bool yalnizVt = false}) async {
    final b = await _baslik(f);
    if (b == null) throw const TamYedekHata('degil');
    if ((b.$1['duzen'] as int) > duzen) throw const TamYedekHata('yeni');
    final d = await (await getTemporaryDirectory()).createTemp('ofis_ac_');
    try {
      final gizli = YedekSifre.testGizli, yol = f.path, bas = b.$2, hedef = d.path;
      final sorun = await Isolate.run(() => _coz(yol, bas, hedef, yalnizVt, gizli));
      if (sorun != null) {
        Gunluk.yaz('YEDEK açılamadı HATA $sorun');
        throw const TamYedekHata('bozuk');
      }
      // Dosyanın başı şifresizdir; gerçek bilgi paketin içindekidir.
      final ic = jsonDecode(await File(p.join(d.path, 'ofis.json')).readAsString()) as Map<String, dynamic>;
      return AcikYedek(d, OfisYedegi(f, await f.length(), ic), {
        for (final r in await _oku(p.join(d.path, 'kayitlar.db'), (v) => v.query('ayar')))
          '${r['anahtar']}': '${r['deger'] ?? ''}',
      });
    } on TamYedekHata {
      await d.delete(recursive: true);
      rethrow;
    } catch (e) {
      Gunluk.yaz('YEDEK okunamadı HATA $e');
      try {
        await d.delete(recursive: true);
      } catch (_) {}
      throw const TamYedekHata('bozuk');
    }
  }

  /// Sorun yoksa null. Paketteki dosya sayısı ve boyları da denetlenir.
  static Future<String?> _coz(String yol, int bas, String hedef, bool yalnizVt, String? gizli) async {
    YedekSifre.testGizli = gizli;
    final ham = File(p.join(hedef, '_paket'));
    try {
      final yaz = ham.openWrite();
      await yaz.addStream(File(yol).openRead(bas));
      await yaz.close();
      var zip = ham;
      if (await YedekSifre.sifreliMi(ham)) {
        zip = File('${ham.path}.zip');
        await YedekSifre.coz(ham, zip, hataMetni: 'şifre');
        await ham.delete();
      }
      final girdi = InputFileStream(zip.path);
      try {
        final a = ZipDecoder().decodeStream(girdi);
        final dosyalar = a.files.where((f) => f.isFile).toList();
        final b = dosyalar.where((f) => f.name == 'ofis.json').firstOrNull;
        if (b == null) return 'ofis.json yok';
        final beklenen = ((jsonDecode(utf8.decode(b.content)) as Map)['dosya'] as num).toInt() + 1;
        if (dosyalar.length != beklenen) return 'dosya sayısı ${dosyalar.length}/$beklenen';
        for (final f in dosyalar) {
          if (yalnizVt && f.name != 'kayitlar.db' && f.name != 'ofis.json') continue;
          final y = yedekGuvenliYol(f.name);
          if (y == null) return 'yol ${f.name}';
          final h = File(p.join(hedef, y));
          await h.parent.create(recursive: true);
          final c = OutputFileStream(h.path);
          try {
            f.writeContent(c);
          } finally {
            await c.close();
          }
          if (await h.length() != f.size) return 'boy ${f.name}';
        }
      } finally {
        await girdi.close();
      }
      await zip.delete();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  static Future<T> _oku<T>(String yol, Future<T> Function(Database) f) async {
    final d = await openDatabase(yol, readOnly: true, singleInstance: false);
    try {
      return await f(d);
    } finally {
      await d.close();
    }
  }

  static Future<void> _vtDogrula(String yol, Map<String, Object?>? beklenen) => _oku(yol, (d) async {
    if ((await d.rawQuery('PRAGMA integrity_check')).first.values.first != 'ok') throw const TamYedekHata('bozuk');
    if (await d.getVersion() > Db.surum) throw const TamYedekHata('yeni');
    if (beklenen == null) return;
    for (final t in ['mulk', 'musteri']) {
      if (Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM $t')) != beklenen[t]) {
        throw const TamYedekHata('bozuk');
      }
    }
  });

  // ---------------- Geri yükleme ----------------

  /// Ofisi yedeğin alındığı ana döndürür. Bütün tablolar tek işlemde değişir: bir yerde hata olursa hiçbir kayıt
  /// değişmemiş olur. Çağıran önce o anki hâlin yedeğini alır ([AgMotor.geriYukle]).
  static Future<void> geriYukle(AppState s, AgMotor ag, AcikYedek y, {bool simdikiParola = false}) async {
    if (ag.bagliMod) throw const TamYedekHata('bagli');
    // Eski sürümün yedeğiyse kopya önce bugünkü düzene getirilir.
    final kopya = await Db.open(path: y.vt);
    await agTablolariKur(kopya.db);
    await TelEsitleyici.tablolariKur(kopya.db);
    await kopya.db.close();

    // Dosyalar önce gelir: kayıtlar değişmeden diskte yer kalmadığı anlaşılsın.
    Future<void> kopyala(String alt, Directory hedef) async {
      final k = Directory(p.join(y.klasor.path, alt));
      if (!await k.exists()) return;
      await hedef.create(recursive: true);
      await for (final f in k.list()) {
        if (f is! File) continue;
        final h = File(p.join(hedef.path, p.basename(f.path)));
        if (await h.exists() && await h.length() == await f.length()) continue;
        final g = await f.copy('${h.path}.geliyor');
        if (await h.exists()) await h.delete();
        await g.rename(h.path);
      }
    }

    await kopyala('mulk_foto', await FotoDeposu.klasor());
    await kopyala('dosyalar', await ag.dosyaKlasoru());

    final db = s.db.db;
    await agTablolariKur(db);
    await TelEsitleyici.tablolariKur(db);
    Future<int> sonSira(DatabaseExecutor d, String sema) async =>
        Sqflite.firstIntValue(await d.rawQuery('SELECT MAX(seq) FROM $sema.ag_degisim')) ?? 0;
    await db.execute('ATTACH DATABASE ? AS yedek', [y.vt]);
    try {
      await db.transaction((t) async {
        final eskiSira = await sonSira(t, 'main');
        Future<Set<String>> tablolar(String sema) async => {
          for (final r in await t.rawQuery(
            "SELECT name FROM $sema.sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
          ))
            r['name'] as String,
        };
        Future<List<String>> sutunlar(String sema, String tablo) async => [
          for (final r in await t.rawQuery('PRAGMA $sema.table_info($tablo)')) r['name'] as String,
        ];
        final korunan = [
          for (final r in await t.query('ayar'))
            if (_yerelAyarlar.contains(r['anahtar']) || (simdikiParola && _girisAyarlari.contains(r['anahtar'])))
              Map<String, Object?>.from(r),
        ];
        // Aynı ofisse bağlı bilgisayarların oturumu ve kayıt numarası aralığı bugünkü kalır: yeniden giriş
        // istenmez, aynı aralık iki bilgisayara verilmez, sonradan kapatılan oturum açılmaz.
        final ayniOfis = (s.ayar['ag_ofis_id'] ?? '').isNotEmpty && s.ayar['ag_ofis_id'] == y.ayar['ag_ofis_id'];
        final cihazlar = ayniOfis ? [for (final r in await t.query('ag_cihaz')) Map.of(r)] : const [];
        final oturumlar = ayniOfis ? [for (final r in await t.query('ag_oturum')) Map.of(r)] : const [];
        final yedekte = await tablolar('yedek');
        for (final tablo in await tablolar('main')) {
          await t.execute('DELETE FROM main.$tablo');
          if (!yedekte.contains(tablo)) continue;
          final ortak = (await sutunlar('main', tablo)).toSet().intersection((await sutunlar('yedek', tablo)).toSet());
          final l = ortak.map((c) => '"$c"').join(', ');
          await t.execute('INSERT INTO main.$tablo($l) SELECT $l FROM yedek.$tablo');
        }
        // Silinmiş kayıtların numaraları yeniden verilmesin.
        await t.execute('DELETE FROM main.sqlite_sequence');
        await t.execute('INSERT INTO main.sqlite_sequence(name, seq) SELECT name, seq FROM yedek.sqlite_sequence');

        for (final a in _yerelAyarlar) {
          await t.delete('ayar', where: 'anahtar = ?', whereArgs: [a]);
        }
        for (final r in korunan) {
          await t.insert('ayar', r, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        if (ayniOfis) {
          for (final r in cihazlar) {
            await t.insert('ag_cihaz', r, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await t.delete('ag_oturum');
          final kisiler = {for (final k in await t.query('ag_kullanici')) k['kullanici']};
          for (final r in oturumlar.where((r) => kisiler.contains(r['kullanici']))) {
            await t.insert('ag_oturum', r);
          }
        }
        // Telefon: ortak kimlikler kalır, "en son anlaşılan" silinir ve eşleşme kalkar. Yeniden eşleşince telefon
        // bütün kayıtlarını gösterir; yedekten sonra telefonda kalan yeni kayıtlar geri gelir.
        await t.delete('tel_durum');
        await t.insert('ayar', {
          'anahtar': 'tel_anahtar',
          'deger': TelEsitleyici.yeniUuid(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        // Bağlı bilgisayarlar: sıra ileri atlar, bu sınırın gerisinde kalan ofisi baştan alır.
        final yeniSira = await sonSira(t, 'main');
        final sinir = (eskiSira > yeniSira ? eskiSira : yeniSira) + siraAtlama;
        await t.insert('ag_degisim', {
          'seq': sinir,
          'tablo': 'yedek',
          'id': 0,
          'islem': 'sil',
          'zaman': DateTime.now().millisecondsSinceEpoch,
        });
        await t.insert('ayar', {
          'anahtar': 'ag_tam_sinir',
          'deger': '$sinir',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    } finally {
      await db.execute('DETACH DATABASE yedek');
    }
    FotoDeposu.geldi();
    await s.load();
    Gunluk.yaz('YEDEK geri yüklendi ${y.bilgi.tarih} ${y.bilgi.mulk} mülk, ${y.bilgi.musteri} müşteri');
  }

  // ---------------- Eski yedekler ----------------

  /// Silinecek otomatik yedekler: yedek alınan son [gun] günün ve son 12 ayın en yenisi kalır. Bilgisayarın saatine
  /// bakılmaz; saat bir gün yanlış olsa bile eski yedekler toptan silinmez.
  /// Elle alınanlara dokunulmaz; geri yükleme ve güncelleme öncesi yedeklerin son 5'i kalır.
  static List<OfisYedegi> fazlalar(List<OfisYedegi> l, {int gun = 30}) {
    final sirali = [...l]..sort((a, b) => b.tarih.compareTo(a.tarih));
    final gunler = <String>{}, aylar = <String>{};
    final sayac = <String, int>{};
    final sil = <OfisYedegi>[];
    for (final y in sirali) {
      final t = y.tarih;
      if (y.tur == 'elle') continue;
      if (y.tur != 'oto') {
        if ((sayac[y.tur] = (sayac[y.tur] ?? 0) + 1) > 5) sil.add(y);
        continue;
      }
      final gunluk = gunler.length < gun && gunler.add('${t.year}-${t.month}-${t.day}');
      final aylik = aylar.length < 12 && aylar.add('${t.year}-${t.month}');
      if (!gunluk && !aylik) sil.add(y);
    }
    return sil;
  }
}
