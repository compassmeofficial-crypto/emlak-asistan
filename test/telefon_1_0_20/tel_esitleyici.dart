import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'package:emlak_asistan/db.dart';

/// Telefon ile bilgisayar eşitlemesinin ortak sabitleri (iki tarafta aynı).
class TelSabit {
  static const port = 47830;
  static const udpPort = 47831;
  static const araMesaji = 'COMPASS_TEL_ARA';
  static const cevapMesaji = 'COMPASS_TEL';
  static const sema = 'compasspro';

  /// Karekodun anahtarı tek kullanımlıktır ve en çok 10 dakika geçer; telefon onaylanınca kendi anahtarını alır.
  /// Karekod: https://compasspro.com.tr/eslestir#k2=<anahtar>&f=<sertifika izi>&c=<bilgisayar adı>&a=<ip,ip>&p=<port>
  /// Web adresi olduğu için telefonun kendi kamerası da açar. Bilgiler # işaretinden sonra durur:
  /// tarayıcı o kısmı siteye göndermez, anahtar internete çıkmaz.
  /// Anahtar bilerek "k2" adıyla gider: şifresiz konuşan eski telefon sürümü onu okuyup ağa açık yazamaz.
  static const baglanti = 'https://compasspro.com.tr/eslestir';

  static String karekod({required String anahtar, required String iz, required String ad, required List<String> adresler, int? port}) =>
      '$baglanti#${_bilgi(anahtar, iz, ad, adresler, port)}';

  /// Kameradan açılmayı bilmeyen telefon sürümlerinin (1.0.15 öncesi) uygulama içinden okuduğu karekod.
  static String eskiKarekod({required String anahtar, required String iz, required String ad, required List<String> adresler, int? port}) =>
      '$sema://eslestir?${_bilgi(anahtar, iz, ad, adresler, port)}';

  static String _bilgi(String anahtar, String iz, String ad, List<String> adresler, int? port) =>
      Uri(queryParameters: {'k2': anahtar, 'f': iz, 'c': ad, 'a': adresler.join(','), 'p': '${port ?? TelSabit.port}'}).query;

  /// Karekodun ya da kameradan gelen bağlantının içindeki bilgiler; bizim değilse null.
  static Map<String, String>? coz(String metin) {
    final u = Uri.tryParse(metin.trim());
    if (u == null) return null;
    final Map<String, String> b;
    try {
      if (u.scheme == sema && u.host == 'eslestir') {
        b = u.queryParameters;
      } else if (u.scheme == 'https' && u.host == 'compasspro.com.tr' && u.path == '/eslestir') {
        b = Uri.splitQueryString(u.fragment);
      } else {
        return null;
      }
    } catch (_) {
      return null; // bozuk kodlanmış adres
    }
    // "k": bağlantısı şifresiz olan eski programın karekodu (tanınır ama bağlanılmaz).
    return b.containsKey('k2') || b.containsKey('k') ? b : null;
  }

  /// Bilgisayarın eşleşme dönemi. Değişince (ofise katılma, yedekten geri yükleme) iki taraf da eski
  /// anlaşmayı unutur; aynı kalınca telefon yeniden eşleşse de silinen kayıtlar geri gelmez.
  static String taban(String anahtar) => sha256.convert(utf8.encode('taban:$anahtar')).toString().substring(0, 24);

  /// Karekoddaki "ip:port" bu ağdaki bir bilgisayara mı gidiyor? Kameradan ya da bir web sayfasından gelen bağlantı,
  /// kullanıcının adını ve yetki numarasını internetteki bir sunucuya göndertemesin diye yalnızca özel adresler kabul edilir.
  static bool yerelAdres(String adres) {
    final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3}):(\d{1,5})$').firstMatch(adres);
    if (m == null) return false;
    final n = [for (var i = 1; i <= 5; i++) int.parse(m.group(i)!)];
    if (n.take(4).any((x) => x > 255) || n[4] < 1 || n[4] > 65535) return false;
    return n[0] == 10 || n[0] == 127 || (n[0] == 172 && n[1] >= 16 && n[1] <= 31) || (n[0] == 192 && n[1] == 168) || (n[0] == 169 && n[1] == 254);
  }

  /// Anahtarın kısa özeti (ağda yayınlanır; anahtarın kendisi yayınlanmaz).
  static String anahtarOzeti(String anahtar) => sha1.convert(utf8.encode('tel:$anahtar')).toString().substring(0, 12);
}

/// Bir kaydın öteki tarafa giden hâli. Kayıtlar her iki tarafta kendi numarasını korur;
/// iki taraf kaydı ortak [uuid] ile tanır, bağlı kayıt numaraları da uuid'e çevrilerek taşınır.
class TelDegisim {
  TelDegisim({
    required this.tablo,
    required this.uuid,
    required this.sil,
    required this.zaman,
    required this.ozet,
    this.veri,
  });
  final String tablo, uuid, ozet;
  final bool sil;
  final int zaman;
  final Map<String, Object?>? veri;

  Map<String, Object?> toJson() => {
    'tablo': tablo,
    'uuid': uuid,
    'sil': sil,
    'zaman': zaman,
    'ozet': ozet,
    if (veri != null) 'veri': veri,
  };

  factory TelDegisim.fromJson(Map<String, dynamic> j) => TelDegisim(
    tablo: j['tablo'] as String? ?? '',
    uuid: j['uuid'] as String? ?? '',
    sil: j['sil'] == true,
    zaman: (j['zaman'] as num?)?.toInt() ?? 0,
    ozet: j['ozet'] as String? ?? '',
    veri: j['veri'] == null ? null : Map<String, Object?>.from(j['veri'] as Map),
  );
}

/// Kullanıcıya sorulacak toplu silme.
class TopluSilme {
  const TopluSilme({required this.musteri, required this.mulk, required this.randevu});
  final int musteri, mulk, randevu;
  int get toplam => musteri + mulk + randevu;
}

/// Telefon ile bilgisayar arasında birebir tam eşitleme.
///
/// Her taraf kendi veritabanını tarar: her kaydın içeriğinin özetini tutar ve özet değiştikçe
/// değişim zamanını yazar. Karşı tarafla en son anlaşılan özetten farklı olan kayıtlar gönderilir.
/// Aynı kayıt iki tarafta da değiştiyse son değiştiren kazanır. Uygulama veritabanının şemasına
/// dokunmaz; yalnızca kendi iki tablosunu (tel_kimlik, tel_durum) kullanır.
class TelEsitleyici {
  TelEsitleyici(this.db);
  final Db db;
  Database get _d => db.db;

  /// Eşitlenen tablolar; bağlı kayıtlardan önce bağlandıkları gelir.
  static const tablolar = ['musteri', 'mulk', 'talep', 'aktivite', 'hatirlatici', 'randevu', 'degerleme', 'emsal', 'kira'];

  /// Tablo › (sütun › bağlandığı tablo).
  static const baglar = {
    'mulk': {'sahip_musteri_id': 'musteri'},
    'talep': {'musteri_id': 'musteri'},
    'aktivite': {'musteri_id': 'musteri', 'mulk_id': 'mulk'},
    'hatirlatici': {'musteri_id': 'musteri', 'mulk_id': 'mulk'},
    'randevu': {'musteri_id': 'musteri', 'mulk_id': 'mulk'},
    'degerleme': {'mulk_id': 'mulk'},
    'emsal': {'mulk_id': 'mulk'},
    'kira': {'mulk_id': 'mulk', 'musteri_id': 'musteri'},
  };

  static const silOzeti = 'SIL';

  static Future<void> tablolariKur(Database d) async {
    await d.execute(
      'CREATE TABLE IF NOT EXISTS tel_kimlik(uuid TEXT PRIMARY KEY, tablo TEXT NOT NULL, yerel INTEGER, '
      'ozet TEXT NOT NULL, zaman INTEGER NOT NULL, silindi INTEGER NOT NULL DEFAULT 0)',
    );
    await d.execute('CREATE INDEX IF NOT EXISTS idx_tel_kimlik_yerel ON tel_kimlik(tablo, yerel)');
    await d.execute(
      'CREATE TABLE IF NOT EXISTS tel_durum(cihaz TEXT NOT NULL, uuid TEXT NOT NULL, ozet TEXT NOT NULL, '
      'PRIMARY KEY(cihaz, uuid))',
    );
  }

  Future<void> kur() => tablolariKur(_d);

  static final _rnd = Random.secure();
  static String yeniUuid() {
    final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
    return b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  }

  static String ozetle(Map<String, Object?> veri) {
    final anahtarlar = veri.keys.toList()..sort();
    final s = jsonEncode({for (final k in anahtarlar) k: veri[k]});
    return sha1.convert(utf8.encode(s)).toString();
  }

  /// Veritabanını tarar, kayıt kimliklerini ve özetlerini günceller; her kaydın taşınacak hâlini döner.
  Future<Map<String, Map<String, Object?>>> tara({int? simdi}) async {
    final zaman = simdi ?? DateTime.now().millisecondsSinceEpoch;
    final uuidOf = <String, Map<int, String>>{};
    final veriler = <String, Map<String, Object?>>{};
    final kimlikler = await _d.query('tel_kimlik');
    final tabloKimlik = <String, Map<int, Map<String, Object?>>>{};
    for (final k in kimlikler) {
      final y = k['yerel'];
      if (y is int && k['silindi'] == 0) (tabloKimlik[k['tablo'] as String] ??= {})[y] = k;
    }
    final b = _d.batch();
    for (final t in tablolar) {
      final mevcut = tabloKimlik[t] ?? const {};
      final gorulen = <int>{};
      final harita = uuidOf[t] = {};
      for (final r in await _d.query(t)) {
        final id = r['id'] as int;
        gorulen.add(id);
        final k = mevcut[id];
        final uuid = (k?['uuid'] as String?) ?? yeniUuid();
        harita[id] = uuid;
        final veri = Map<String, Object?>.from(r)..remove('id');
        baglar[t]?.forEach((sutun, hedef) {
          final v = veri[sutun];
          veri[sutun] = v is int ? (uuidOf[hedef] ?? const <int, String>{})[v] : null;
        });
        veriler[uuid] = veri;
        final ozet = ozetle(veri);
        if (k == null) {
          b.insert('tel_kimlik', {
            'uuid': uuid,
            'tablo': t,
            'yerel': id,
            'ozet': ozet,
            'zaman': zaman,
            'silindi': 0,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        } else if (k['ozet'] != ozet) {
          b.update('tel_kimlik', {'ozet': ozet, 'zaman': zaman}, where: 'uuid = ?', whereArgs: [uuid]);
        }
      }
      for (final e in mevcut.entries) {
        if (!gorulen.contains(e.key)) {
          b.update(
            'tel_kimlik',
            {'ozet': silOzeti, 'zaman': zaman, 'silindi': 1},
            where: 'uuid = ?',
            whereArgs: [e.value['uuid']],
          );
        }
      }
    }
    await b.commit(noResult: true);
    return veriler;
  }

  /// [cihaz] ile en son anlaşılandan bu yana değişen kayıtlar.
  Future<List<TelDegisim>> bekleyenler(String cihaz) async {
    final veriler = await tara();
    final durum = {
      for (final r in await _d.query('tel_durum', where: 'cihaz = ?', whereArgs: [cihaz]))
        r['uuid'] as String: r['ozet'] as String,
    };
    final l = <TelDegisim>[];
    for (final k in await _d.query('tel_kimlik')) {
      final uuid = k['uuid'] as String;
      final ozet = k['ozet'] as String;
      final onceki = durum[uuid];
      if (onceki == ozet) continue;
      final sil = k['silindi'] == 1;
      // Karşı tarafın hiç görmediği ve burada silinmiş kaydı göndermeye gerek yok.
      if (sil && onceki == null) continue;
      l.add(
        TelDegisim(
          tablo: k['tablo'] as String,
          uuid: uuid,
          sil: sil,
          zaman: k['zaman'] as int,
          ozet: ozet,
          veri: sil ? null : veriler[uuid],
        ),
      );
    }
    l.sort((a, b) => tablolar.indexOf(a.tablo).compareTo(tablolar.indexOf(b.tablo)));
    return l;
  }

  /// Aynı kayıt iki tarafta da değiştiyse son değişiklik kazanır (eşitlikte [yerelKazanir]).
  /// Dönen: (uygulanacak gelenler, gönderilecek yerel değişiklikler).
  static (List<TelDegisim>, List<TelDegisim>) coz(
    List<TelDegisim> gelen,
    List<TelDegisim> yerel, {
    bool yerelKazanir = true,
  }) {
    final y = {for (final d in yerel) d.uuid: d};
    final g = {for (final d in gelen) d.uuid: d};
    final uygula = <TelDegisim>[];
    for (final d in gelen) {
      final b = y[d.uuid];
      if (b == null) {
        uygula.add(d);
      } else if (b.ozet == d.ozet) {
        continue;
      } else if (d.zaman > b.zaman || (d.zaman == b.zaman && !yerelKazanir)) {
        uygula.add(d);
      }
    }
    final gonder = <TelDegisim>[];
    for (final d in yerel) {
      final a = g[d.uuid];
      if (a == null) {
        gonder.add(d);
      } else if (a.ozet == d.ozet) {
        continue;
      } else if (!(a.zaman > d.zaman || (a.zaman == d.zaman && !yerelKazanir))) {
        gonder.add(d);
      }
    }
    return (uygula, gonder);
  }

  /// Karşı taraf bu değişiklikleri aldı: artık iki taraf bu özetlerde anlaşıyor.
  Future<void> onayla(String cihaz, Iterable<({String uuid, String ozet})> l) async {
    final b = _d.batch();
    for (final x in l) {
      b.insert('tel_durum', {
        'cihaz': cihaz,
        'uuid': x.uuid,
        'ozet': x.ozet,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
  }

  /// Gelen değişiklikleri yazar. Her yazma [sarmala] içinde yapılır (masaüstünde ofis kancası için).
  /// Uygulananları döner; yazılamayan (ör. yetki yok) atlanır.
  Future<List<TelDegisim>> uygula(
    String cihaz,
    List<TelDegisim> gelen, {
    Future<void> Function(Future<void> Function() yaz)? sarmala,
  }) async {
    final sirali = [...gelen]..sort((a, b) => tablolar.indexOf(a.tablo).compareTo(tablolar.indexOf(b.tablo)));
    final uygulanan = <TelDegisim>[];
    for (final d in sirali) {
      if (!tablolar.contains(d.tablo)) continue;
      try {
        Future<void> yaz() => _birini(d);
        if (sarmala == null) {
          await yaz();
        } else {
          await sarmala(yaz);
        }
        uygulanan.add(d);
      } catch (_) {}
    }
    await onayla(cihaz, [for (final d in uygulanan) (uuid: d.uuid, ozet: d.ozet)]);
    return uygulanan;
  }

  /// Gelen değişiklikler uygulanırsa kaç müşteri, mülk ve randevunun silineceği.
  Future<TopluSilme> silinecekler(List<TelDegisim> gelen) async {
    final sayi = {'musteri': 0, 'mulk': 0, 'randevu': 0};
    for (final d in gelen) {
      if (d.sil && sayi.containsKey(d.tablo) && await _yerelId(d.uuid) != null) sayi[d.tablo] = sayi[d.tablo]! + 1;
    }
    return TopluSilme(musteri: sayi['musteri']!, mulk: sayi['mulk']!, randevu: sayi['randevu']!);
  }

  /// Bu silme kullanıcıya sorulmalı mı (ör. bilgisayar ofise katılıp kendi kayıtlarını boşalttı)?
  /// [onceki]: son 24 saatte sorulmadan uygulanan silme sayısı; parça parça gelen silme de toplu sayılır.
  Future<bool> silmeSorulmali(TopluSilme n, {int onceki = 0}) async {
    if (n.toplam == 0) return false;
    var hepsi = 0;
    for (final (tablo, silinen) in [('musteri', n.musteri), ('mulk', n.mulk), ('randevu', n.randevu)]) {
      final mevcut = Sqflite.firstIntValue(await _d.rawQuery('SELECT COUNT(*) FROM $tablo')) ?? 0;
      // Son müşteri ya da son mülk tek başına da sorulur; son randevu sorulmaz (randevu silmek olağandır).
      if (tablo != 'randevu' && silinen > 0 && silinen >= mevcut) return true;
      hepsi += mevcut;
    }
    // Telefonda hiç müşteri, mülk ve randevu kalmayacaksa her zaman sorulur.
    if (n.toplam >= hepsi) return true;
    final silinen = n.toplam + onceki;
    return silinen >= 5 || (silinen >= 2 && silinen * 2 >= hepsi + onceki);
  }

  /// Buradaki kayıtlar korunacak: karşı tarafın eski silmesi sonradan yeniden eşleşilse de bunları geçemez.
  Future<void> sahiplen() =>
      _d.update('tel_kimlik', {'zaman': DateTime.now().millisecondsSinceEpoch}, where: 'silindi = 0');

  Future<int?> _yerelId(String uuid) async {
    final r = await _d.query('tel_kimlik', where: 'uuid = ? AND silindi = 0', whereArgs: [uuid], limit: 1);
    return r.isEmpty ? null : r.first['yerel'] as int?;
  }

  Future<void> _birini(TelDegisim d) async {
    final id = await _yerelId(d.uuid);
    if (d.sil) {
      if (id != null) await db.delete(d.tablo, id);
      await _d.insert('tel_kimlik', {
        'uuid': d.uuid,
        'tablo': d.tablo,
        'yerel': id,
        'ozet': silOzeti,
        'zaman': d.zaman,
        'silindi': 1,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return;
    }
    final veri = Map<String, Object?>.from(d.veri ?? const {})..remove('id');
    for (final e in (baglar[d.tablo] ?? const <String, String>{}).entries) {
      final v = veri[e.key];
      veri[e.key] = v is String ? await _yerelId(v) : null;
    }
    var yerel = id;
    if (yerel != null && (await _d.query(d.tablo, columns: ['id'], where: 'id = ?', whereArgs: [yerel])).isNotEmpty) {
      await db.update(d.tablo, yerel, veri);
    } else {
      yerel = await db.insert(d.tablo, veri);
    }
    await _d.insert('tel_kimlik', {
      'uuid': d.uuid,
      'tablo': d.tablo,
      'yerel': yerel,
      'ozet': d.ozet,
      'zaman': d.zaman,
      'silindi': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Resim dosyasının tarihi (ms); dosya yoksa 0.
  static Future<int> dosyaZamani(String klasor, String ad) async {
    if (ad.isEmpty) return 0;
    try {
      return (await File('$klasor${Platform.pathSeparator}$ad').lastModified()).millisecondsSinceEpoch;
    } catch (_) {
      return 0;
    }
  }

  /// Mülklerin fotoğraf ve video dosya adları.
  Future<Set<String>> medyaAdlari() async {
    final l = <String>{};
    for (final r in await _d.query('mulk', columns: ['fotolar', 'videolar'])) {
      for (final ham in [r['fotolar'], r['videolar']]) {
        if (ham is! String || ham.isEmpty) continue;
        try {
          final j = jsonDecode(ham);
          if (j is! List) continue;
          for (final e in j) {
            final ad = e is String ? e : (e is Map && e['ad'] is String ? e['ad'] as String : '');
            if (guvenliAd(ad)) l.add(ad);
          }
        } catch (_) {}
      }
    }
    return l;
  }

  static bool guvenliAd(String ad) =>
      ad.isNotEmpty && ad.length < 200 && !ad.contains('/') && !ad.contains('\\') && !ad.contains('..');

  /// Eşleşme kaldırılınca karşı tarafla anlaşılan özetler silinir (kimlikler kalır).
  Future<void> unut(String cihaz) => _d.delete('tel_durum', where: 'cihaz = ?', whereArgs: [cihaz]);
}
