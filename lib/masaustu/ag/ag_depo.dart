import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../giris.dart' show Giris;
import 'ag_ortak.dart';
import 'ofis_kodu.dart' show KatilmaIstegi;
import 'prim.dart';

/// Ana bilgisayardaki oturum (giriş yapmış kişi).
class AgOturum {
  const AgOturum({
    required this.kullanici,
    required this.ad,
    required this.rol,
    required this.yetkiler,
    this.cihaz = '',
  });
  final String kullanici, ad, rol, cihaz;
  final Map<String, bool> yetkiler;
  bool get yonetici => rol == 'yonetici';
  bool yetkili(String? y) => y == null || yonetici || yetkiler[y] == true;
}

class AgSonuc {
  AgSonuc();
  final kabul = <int>[];
  final red = <AgDegisim>[];
  final eksikMedya = <String>{};
}

/// Ana bilgisayarın veri işleri: değişiklikleri uygular, sıraya yazar, geçmişi tutar;
/// kullanıcılar, mesajlar ve dosyalar. Ağ katmanından bağımsızdır (testte doğrudan çağrılır).
class AgDepo {
  AgDepo(this.db, this.dosyaKlasoru, this.medyaKlasoru, {required this.yonetici});
  final Database db;

  /// Mesaj ekleri ve ortak klasör dosyaları.
  final Directory dosyaKlasoru;

  /// Mülk fotoğraf/video klasörü (FotoDeposu ile aynı).
  final Directory medyaKlasoru;

  /// Ana bilgisayardaki yönetici hesabı (kullanıcı adı, ad, tuz, özet).
  final ({String kullanici, String ad, String tuz, String ozet}) Function() yonetici;

  // ---------- Değişiklikler ----------

  Future<Map<String, Object?>?> satir(String tablo, int id) async {
    final r = await db.query(tablo, where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : satirKopya(r.first);
  }

  Future<({int zaman, String kim, String olusturan})?> surum(String tablo, int id) async {
    final r = await db.query('ag_surum', where: 'tablo = ? AND id = ?', whereArgs: [tablo, id], limit: 1);
    if (r.isEmpty) return null;
    return (
      zaman: (r.first['zaman'] as int?) ?? 0,
      kim: (r.first['kim'] as String?) ?? '',
      olusturan: (r.first['olusturan'] as String?) ?? '',
    );
  }

  static Map<String, List<Object?>> fark(Map<String, Object?>? eski, Map<String, Object?>? yeni) {
    final f = <String, List<Object?>>{};
    if (yeni == null) {
      final ad = eski?['baslik'] ?? eski?['ad'] ?? eski?['metin'];
      if (ad != null) f['_ad'] = [ad, null];
      return f;
    }
    if (eski == null) {
      final ad = yeni['baslik'] ?? yeni['ad'] ?? yeni['metin'];
      if (ad != null) f['_ad'] = [null, ad];
      return f;
    }
    for (final k in yeni.keys) {
      if (k == 'id') continue;
      if ('${eski[k]}' != '${yeni[k]}') f[k] = [eski[k], yeni[k]];
    }
    final ad = yeni['baslik'] ?? yeni['ad'];
    if (ad != null) f['_ad'] = [ad, ad];
    return f;
  }

  /// Bir değişikliği sıraya ve geçmişe yazar; sıra numarasını döner.
  Future<int> kaydet(
    String tablo,
    int id,
    String islem,
    Map<String, Object?>? eski,
    Map<String, Object?>? yeni,
    int zaman,
    String kim,
  ) async {
    final s = await surum(tablo, id);
    final olusturan = s?.olusturan.isNotEmpty == true ? s!.olusturan : kim;
    await db.insert('ag_surum', {
      'tablo': tablo,
      'id': id,
      'zaman': zaman,
      'kim': kim,
      'olusturan': olusturan,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final seq = await db.insert('ag_degisim', {
      'tablo': tablo,
      'id': id,
      'islem': islem,
      'veri': yeni == null ? null : jsonEncode(yeni),
      'zaman': zaman,
      'kim': kim,
      'olusturan': olusturan,
    });
    final f = fark(eski, yeni);
    if (f.isNotEmpty || islem != 'guncelle') {
      await db.insert('ag_gecmis', {
        'tablo': tablo,
        'kayit': id,
        'islem': islem,
        'kim': kim,
        'zaman': zaman,
        'fark': jsonEncode(f),
      });
    }
    return seq;
  }

  /// Bağlı bilgisayardan gelen değişiklikleri uygular. Son kaydeden geçerlidir; daha eski bir
  /// değişiklik reddedilir ve kaydın güncel hâli geri gönderilir.
  Future<AgSonuc> uygula(List<(int, AgDegisim)> gelen, AgOturum o) async {
    final sonuc = AgSonuc();
    for (final (yerelSeq, d) in gelen) {
      if (!AgSabit.esitlenen.contains(d.tablo)) {
        sonuc.kabul.add(yerelSeq);
        continue;
      }
      final gerek =
          (d.tablo == 'ag_sorumlu' || d.tablo == 'ag_hedef' || d.tablo == 'ag_prim_oran')
              ? (o.yonetici ? null : '_yonetici')
              : Yetki.gerekli(d.tablo, d.islem);
      final s = await surum(d.tablo, d.id);
      final eski = await satir(d.tablo, d.id);
      if ((gerek != null && !o.yetkili(gerek)) || (s != null && s.zaman > d.zaman)) {
        sonuc.kabul.add(yerelSeq);
        sonuc.red.add(
          AgDegisim(
            tablo: d.tablo,
            id: d.id,
            islem: eski == null ? 'sil' : 'guncelle',
            veri: eski == null ? null : _primSuz(d.tablo, eski, o),
            zaman: s?.zaman ?? 0,
            kim: s?.kim ?? '',
            olusturan: s?.olusturan ?? '',
          ),
        );
        continue;
      }
      if (d.islem == 'sil') {
        await db.delete(d.tablo, where: 'id = ?', whereArgs: [d.id]);
      } else if (d.veri != null) {
        await db.insert(d.tablo, {...d.veri!, 'id': d.id}, conflictAlgorithm: ConflictAlgorithm.replace);
        if (d.tablo == 'mulk') sonuc.eksikMedya.addAll(await eksikMedya(d.veri!));
      }
      await kaydet(d.tablo, d.id, d.islem, eski, d.islem == 'sil' ? null : d.veri, d.zaman, o.kullanici);
      sonuc.kabul.add(yerelSeq);
    }
    return sonuc;
  }

  /// Mülk satırındaki fotoğraf ve videolardan bu bilgisayarda olmayanlar.
  Future<List<String>> eksikMedya(Map<String, Object?> mulk) async {
    final l = <String>[];
    for (final alan in const ['fotolar', 'videolar']) {
      for (final ad in medyaAdlari(mulk[alan])) {
        if (!await File(p.join(medyaKlasoru.path, ad)).exists()) l.add(ad);
      }
    }
    return l;
  }

  static List<String> medyaAdlari(Object? ham) {
    if (ham is! String || ham.isEmpty) return const [];
    try {
      final j = jsonDecode(ham);
      if (j is! List) return const [];
      return [
        for (final e in j)
          if (e is String) e else if (e is Map && e['ad'] is String) e['ad'] as String,
      ].where((a) => a.isNotEmpty && !a.contains('/') && !a.contains('\\') && !a.contains('..')).toList();
    } catch (_) {
      return const [];
    }
  }

  /// "Yalnızca kendi müşterileri" yetkisinde görünmeyecek müşteri numaraları.
  Future<Set<int>?> gizliMusteriler(AgOturum o) async {
    if (o.yonetici || o.yetkiler[Yetki.sadeceKendi] != true) return null;
    final gizli = <int>{};
    final sorumlu = {
      for (final r in await db.query('ag_sorumlu', where: 'tablo = ?', whereArgs: ['musteri']))
        r['kayit'] as int: r['kullanici'] as String?,
    };
    final olusturan = {
      for (final r in await db.query('ag_surum', where: 'tablo = ?', whereArgs: ['musteri']))
        r['id'] as int: r['olusturan'] as String?,
    };
    for (final r in await db.query('musteri', columns: ['id'])) {
      final id = r['id'] as int;
      final sahip = sorumlu[id] ?? olusturan[id];
      if (sahip != o.kullanici) gizli.add(id);
    }
    return gizli;
  }

  bool _gorunur(String tablo, Map<String, Object?>? veri, int id, Set<int>? gizli) {
    if (gizli == null) return true;
    if (tablo == 'musteri') return !gizli.contains(id);
    if (tablo == 'talep' || tablo == 'aktivite' || tablo == 'hatirlatici' || tablo == 'ag_musteri_konum') {
      final m = veri?['musteri_id'];
      return m is! int || !gizli.contains(m);
    }
    return true;
  }

  Future<List<AgDegisim>> degisimler(int sonra, AgOturum o) async {
    final gizli = await gizliMusteriler(o);
    final l = <AgDegisim>[];
    for (final r in await db.query('ag_degisim', where: 'seq > ?', whereArgs: [sonra], orderBy: 'seq', limit: 5000)) {
      var veri = r['veri'] == null ? null : Map<String, Object?>.from(jsonDecode(r['veri'] as String) as Map);
      if (veri != null) {
        veri = _primSuz(r['tablo'] as String, veri, o);
        if (veri == null) {
          // Başkasının primi: gitmez; danışman değiştiyse eski kopyası da silinsin.
          l.add(
            AgDegisim(
              seq: r['seq'] as int,
              tablo: r['tablo'] as String,
              id: r['id'] as int,
              islem: 'sil',
              veri: null,
              zaman: (r['zaman'] as int?) ?? 0,
              kim: (r['kim'] as String?) ?? '',
            ),
          );
          continue;
        }
      }
      final d = AgDegisim(
        seq: r['seq'] as int,
        tablo: r['tablo'] as String,
        id: r['id'] as int,
        islem: r['islem'] as String,
        veri: veri,
        zaman: (r['zaman'] as int?) ?? 0,
        kim: (r['kim'] as String?) ?? '',
        olusturan: (r['olusturan'] as String?) ?? '',
      );
      if (_gorunur(d.tablo, veri, d.id, gizli)) {
        l.add(d);
        if (gizli != null && d.tablo == 'ag_sorumlu' && d.id % 10 == 2) await _sahipDegisti(d, gizli, l);
      } else if (d.tablo == 'musteri') {
        // Görünürlük değiştiyse bağlı bilgisayardan silinsin.
        l.add(AgDegisim(seq: d.seq, tablo: d.tablo, id: d.id, islem: 'sil', veri: null, zaman: d.zaman, kim: d.kim));
      }
    }
    return l;
  }

  /// Müşterinin sorumlusu değişince, yalnızca kendi müşterilerini gören danışmana müşteri bütün kayıtlarıyla
  /// gider ya da bilgisayarından silinir (müşteri kaydının kendisi değişmediği için ayrıca eklenir).
  Future<void> _sahipDegisti(AgDegisim d, Set<int> gizli, List<AgDegisim> l) async {
    final musteri = d.id ~/ 10;
    final sil = gizli.contains(musteri);
    for (final t in ['musteri', 'talep', 'aktivite', 'hatirlatici', 'ag_musteri_konum']) {
      for (final r in await db.query(t, where: t == 'musteri' ? 'id = ?' : 'musteri_id = ?', whereArgs: [musteri])) {
        final id = r['id'] as int;
        final s = await db.query('ag_surum', where: 'tablo = ? AND id = ?', whereArgs: [t, id], limit: 1);
        l.add(
          AgDegisim(
            seq: d.seq,
            tablo: t,
            id: id,
            islem: sil ? 'sil' : 'guncelle',
            veri: sil ? null : satirKopya(r),
            zaman: d.zaman,
            kim: d.kim,
            olusturan: s.isEmpty ? '' : (s.first['olusturan'] as String?) ?? '',
          ),
        );
      }
    }
  }

  /// Prim oranları gizlidir: komisyon yetkisi olmayan yalnızca kendi oranını ve kendi işlerini alır.
  static Map<String, Object?>? _primSuz(String tablo, Map<String, Object?> veri, AgOturum o) {
    if (o.yetkili(Yetki.komisyon)) return veri;
    if (tablo == 'ag_prim_oran') return veri['kullanici'] == o.kullanici ? veri : null;
    if (tablo == 'ag_prim') return Prim.suz(veri, o.kullanici);
    return veri;
  }

  Future<int> sonSeq() async {
    final r = await db.rawQuery('SELECT MAX(seq) AS s FROM ag_degisim');
    return (r.first['s'] as int?) ?? 0;
  }

  /// Son geri yüklemenin sırası; bunun gerisinde kalan bilgisayarın değişiklik listesi artık geçersizdir.
  Future<int> tamSinir() async {
    final r = await db.query('ayar', where: 'anahtar = ?', whereArgs: ['ag_tam_sinir'], limit: 1);
    return r.isEmpty ? 0 : int.tryParse('${r.first['deger']}') ?? 0;
  }

  /// İlk bağlanan bilgisayar için ofisin bütün verisi.
  Future<Map<String, Object?>> tumu(AgOturum o) async {
    final gizli = await gizliMusteriler(o);
    final tablolar = <String, List<Map<String, Object?>>>{};
    for (final t in AgSabit.esitlenen) {
      tablolar[t] = [
        for (final r in await db.query(t))
          if (_gorunur(t, r, r['id'] as int, gizli))
            if (_primSuz(t, r, o) case final v?) satirKopya(v),
      ];
    }
    return {
      'tablolar': tablolar,
      'surumler': [for (final r in await db.query('ag_surum')) satirKopya(r)],
      'sonSeq': await sonSeq(),
    };
  }

  // ---------- Geçmiş ----------

  Future<List<AgOlay>> gecmis(String tablo, int kayit) async => [
    for (final r in await db.query(
      'ag_gecmis',
      where: 'tablo = ? AND kayit = ?',
      whereArgs: [tablo, kayit],
      orderBy: 'no DESC',
      limit: 100,
    ))
      _olay(r),
  ];

  Future<List<AgOlay>> gunluk(DateTime gun) async {
    final a = DateTime(gun.year, gun.month, gun.day).millisecondsSinceEpoch;
    final b = DateTime(gun.year, gun.month, gun.day + 1).millisecondsSinceEpoch;
    return [
      for (final r in await db.query(
        'ag_gecmis',
        where: 'zaman >= ? AND zaman < ? AND tablo NOT IN (?, ?)',
        whereArgs: [a, b, 'ag_belge', 'ag_sorumlu_'],
        orderBy: 'no DESC',
        limit: 500,
      ))
        _olay(r),
    ];
  }

  AgOlay _olay(Map<String, Object?> r) => AgOlay(
    tablo: r['tablo'] as String,
    kayit: r['kayit'] as int,
    islem: r['islem'] as String,
    kim: (r['kim'] as String?) ?? '',
    zaman: DateTime.fromMillisecondsSinceEpoch((r['zaman'] as int?) ?? 0),
    fark: {
      for (final e in (jsonDecode(r['fark'] as String? ?? '{}') as Map).entries)
        e.key as String: List<Object?>.from(e.value as List),
    },
  );

  // ---------- Kullanıcılar ----------

  Future<List<Map<String, Object?>>> kullanicilar() async {
    final y = yonetici();
    return [
      {'kullanici': y.kullanici, 'ad': y.ad, 'rol': 'yonetici', 'yetkiler': jsonEncode(Yetki.rol('yonetici'))},
      for (final r in await db.query('ag_kullanici', orderBy: 'ad'))
        if (r['kullanici'] != y.kullanici)
          satirKopya(r)
            ..remove('tuz')
            ..remove('ozet'),
    ];
  }

  Future<String?> kullaniciEkle(String kullanici, String ad, String sifre, String rol) async {
    final k = kullanici.trim().toLowerCase();
    if (k.isEmpty || k == yonetici().kullanici.toLowerCase()) return 'var';
    final var_ = await db.query('ag_kullanici', where: 'kullanici = ?', whereArgs: [k]);
    if (var_.isNotEmpty) return 'var';
    final tuz = Giris.tuzUret();
    await db.insert('ag_kullanici', {
      'kullanici': k,
      'ad': ad.trim(),
      'tuz': tuz,
      'ozet': Giris.ozet(sifre, tuz),
      'rol': rol,
      'yetkiler': jsonEncode(Yetki.rol(rol)),
      'olusturma': DateTime.now().millisecondsSinceEpoch,
    });
    return null;
  }

  Future<void> kullaniciGuncelle(String kullanici, {String? rol, Map<String, bool>? yetkiler, String? ad}) async {
    await db.update(
      'ag_kullanici',
      {if (rol != null) 'rol': rol, if (yetkiler != null) 'yetkiler': jsonEncode(yetkiler), if (ad != null) 'ad': ad},
      where: 'kullanici = ?',
      whereArgs: [kullanici],
    );
  }

  Future<void> sifreSifirla(String kullanici, String sifre) async {
    final tuz = Giris.tuzUret();
    await db.update(
      'ag_kullanici',
      {'tuz': tuz, 'ozet': Giris.ozet(sifre, tuz)},
      where: 'kullanici = ?',
      whereArgs: [kullanici],
    );
    await db.delete('ag_oturum', where: 'kullanici = ?', whereArgs: [kullanici]);
  }

  Future<void> kullaniciSil(String kullanici) async {
    await db.delete('ag_kullanici', where: 'kullanici = ?', whereArgs: [kullanici]);
    await db.delete('ag_oturum', where: 'kullanici = ?', whereArgs: [kullanici]);
  }

  Future<AgOturum?> kullanici(String k) async {
    final y = yonetici();
    if (k == y.kullanici) {
      return AgOturum(kullanici: y.kullanici, ad: y.ad, rol: 'yonetici', yetkiler: Yetki.rol('yonetici'));
    }
    final r = await db.query('ag_kullanici', where: 'kullanici = ?', whereArgs: [k], limit: 1);
    if (r.isEmpty) return null;
    return AgOturum(
      kullanici: k,
      ad: (r.first['ad'] as String?) ?? k,
      rol: (r.first['rol'] as String?) ?? 'danisman',
      yetkiler: Yetki.coz(r.first['yetkiler'] as String?),
    );
  }

  /// Kullanıcı adı ve şifre doğruysa oturum açar: (token, oturum, aralık).
  Future<(String, AgOturum, int)?> giris(String kullaniciAdi, String sifre, String cihaz, String cihazAd) async {
    final k = kullaniciAdi.trim().toLowerCase();
    final y = yonetici();
    bool dogru;
    if (k == y.kullanici.toLowerCase()) {
      dogru = y.ozet.isNotEmpty && Giris.ozet(sifre, y.tuz) == y.ozet;
    } else {
      final r = await db.query('ag_kullanici', where: 'kullanici = ?', whereArgs: [k], limit: 1);
      dogru = r.isNotEmpty && Giris.ozet(sifre, (r.first['tuz'] as String?) ?? '') == r.first['ozet'];
    }
    if (!dogru) return null;
    return oturumAc(k == y.kullanici.toLowerCase() ? y.kullanici : k, cihaz, cihazAd);
  }

  /// Kimliği başka yolla doğrulanmış kişiye (onaylanan istek, ana makinenin taşınması) oturum açar.
  Future<(String, AgOturum, int)?> oturumAc(String k, String cihaz, String cihazAd) async {
    final o = await kullanici(k);
    if (o == null) return null;
    final token = yeniUuid() + yeniUuid();
    await db.insert('ag_oturum', {
      'token': token,
      'kullanici': o.kullanici,
      'cihaz': cihaz,
      'olusturma': DateTime.now().millisecondsSinceEpoch,
    });
    await db.update(
      'ag_kullanici',
      {'son_giris': DateTime.now().millisecondsSinceEpoch},
      where: 'kullanici = ?',
      whereArgs: [o.kullanici],
    );
    return (token, o, await aralikVer(cihaz, cihazAd));
  }

  // ---------- Katılma istekleri ----------

  static String _gizliOzet(String g) => sha256.convert(utf8.encode(g)).toString();

  /// Bekleyen istek kaydeder. Dönen: null (tamam) | var (kullanıcı adı alınmış) | dolu | eksik.
  Future<String?> istekEkle(Map<String, dynamic> j) async {
    String al(String k, [int uzun = 80]) {
      final v = (j[k] as String? ?? '').trim();
      return v.length > uzun ? v.substring(0, uzun) : v;
    }

    final k = al('kullanici', 40).toLowerCase(), ad = al('ad'), gizli = al('gizli', 200);
    if (k.isEmpty || ad.isEmpty || al('tuz').isEmpty || al('ozet').isEmpty || al('cihaz').isEmpty || gizli.length < 30) {
      return 'eksik';
    }
    if (k == yonetici().kullanici.toLowerCase()) return 'var';
    if ((await db.query('ag_kullanici', where: 'kullanici = ?', whereArgs: [k], limit: 1)).isNotEmpty) return 'var';
    final simdi = DateTime.now().millisecondsSinceEpoch;
    await db.delete('ag_istek', where: 'zaman < ?', whereArgs: [simdi - const Duration(days: 30).inMilliseconds]);
    // Aynı bilgisayar yeniden istek gönderirse eskisinin yerine geçer.
    await db.delete('ag_istek', where: 'cihaz = ?', whereArgs: [al('cihaz')]);
    final bekleyen = await istekler();
    if (bekleyen.any((i) => i.kullanici == k)) return 'var';
    if (bekleyen.length >= 20) return 'dolu';
    await db.insert('ag_istek', {
      'kullanici': k,
      'ad': ad,
      'tuz': al('tuz'),
      'ozet': al('ozet', 200),
      'cihaz': al('cihaz'),
      'cihaz_ad': al('cihazAd'),
      'zaman': simdi,
      'durum': 'bekliyor',
      'gizli': _gizliOzet(gizli),
    });
    return null;
  }

  Future<List<KatilmaIstegi>> istekler() async => [
    for (final r in await db.query('ag_istek', where: 'durum = ?', whereArgs: ['bekliyor'], orderBy: 'zaman'))
      KatilmaIstegi.satirdan(r),
  ];

  /// Yöneticinin kararı. Onaylanınca danışman hesabı isteği gönderenin belirlediği parolayla açılır.
  /// Dönen: null (tamam) | yok (istek artık beklemiyor) | var (kullanıcı adı bu arada alınmış).
  Future<String?> istekKarar(int no, bool onay) => db.transaction((t) async {
    final l = await t.query('ag_istek', where: 'no = ? AND durum = ?', whereArgs: [no, 'bekliyor']);
    if (l.isEmpty) return 'yok';
    final r = l.first;
    if (onay) {
      if (r['kullanici'] == yonetici().kullanici.toLowerCase()) return 'var';
      if ((await t.query('ag_kullanici', where: 'kullanici = ?', whereArgs: [r['kullanici']])).isNotEmpty) return 'var';
      await t.insert('ag_kullanici', {
        'kullanici': r['kullanici'],
        'ad': r['ad'],
        'tuz': r['tuz'],
        'ozet': r['ozet'],
        'rol': 'danisman',
        'yetkiler': jsonEncode(Yetki.rol('danisman')),
        'olusturma': DateTime.now().millisecondsSinceEpoch,
      });
    }
    await t.update('ag_istek', {'durum': onay ? 'onay' : 'red'}, where: 'no = ?', whereArgs: [no]);
    return null;
  });

  final _teslimler = <int, DateTime>{};

  /// İsteği gönderen bilgisayar sorar: bekliyor | red | yok; onaylandıysa oturumu da döner.
  Future<(String, (String, AgOturum, int)?)> istekDurumu(String gizli) async {
    final l = await db.query('ag_istek', where: 'gizli = ?', whereArgs: [_gizliOzet(gizli)], limit: 1);
    if (l.isEmpty) return ('yok', null);
    final r = l.first, d = r['durum'] as String? ?? '';
    // Onay bir kez teslim edilir. Cevap yolda kaybolduysa 10 dakika içinde yeniden sorulabilir, sonra geçersizdir.
    final no = r['no'] as int;
    if (d == 'teslim') {
      final ilk = _teslimler[no];
      if (ilk == null || DateTime.now().difference(ilk).abs() > const Duration(minutes: 10)) return ('yok', null);
    } else if (d != 'onay') {
      return (d, null);
    } else {
      _teslimler[no] = DateTime.now();
      await db.update('ag_istek', {'durum': 'teslim'}, where: 'no = ?', whereArgs: [no]);
    }
    final o = await oturumAc(r['kullanici'] as String, r['cihaz'] as String? ?? '', r['cihaz_ad'] as String? ?? '');
    return o == null ? ('yok', null) : ('onay', o);
  }

  Future<AgOturum?> oturum(String? token) async {
    if (token == null || token.isEmpty) return null;
    final r = await db.query('ag_oturum', where: 'token = ?', whereArgs: [token], limit: 1);
    if (r.isEmpty) return null;
    final o = await kullanici(r.first['kullanici'] as String);
    if (o == null) return null;
    return AgOturum(
      kullanici: o.kullanici,
      ad: o.ad,
      rol: o.rol,
      yetkiler: o.yetkiler,
      cihaz: (r.first['cihaz'] as String?) ?? '',
    );
  }

  /// Her bağlı bilgisayara bir kez numara aralığı verilir (1, 2, 3...).
  Future<int> aralikVer(String cihaz, String ad) async {
    final r = await db.query('ag_cihaz', where: 'cihaz = ?', whereArgs: [cihaz], limit: 1);
    if (r.isNotEmpty) return r.first['aralik'] as int;
    final m = await db.rawQuery('SELECT MAX(aralik) AS a FROM ag_cihaz');
    final yeni = ((m.first['a'] as int?) ?? 0) + 1;
    await db.insert('ag_cihaz', {'cihaz': cihaz, 'aralik': yeni, 'ad': ad});
    return yeni;
  }

  // ---------- Mesajlar ----------

  Future<AgMesaj> mesajEkle(AgMesaj m) async {
    final var_ = await db.query('ag_mesaj', where: 'uuid = ?', whereArgs: [m.uuid], limit: 1);
    if (var_.isNotEmpty) return AgMesaj.satirdan(var_.first);
    final r = await db.rawQuery('SELECT MAX(seq) AS s FROM ag_mesaj');
    m.seq = ((r.first['s'] as int?) ?? 0) + 1;
    m.okuyanlar.add(m.kimden);
    m.bekliyor = false;
    await db.insert('ag_mesaj', m.satir());
    return m;
  }

  Future<List<AgMesaj>> mesajlar(int sonra, String kullanici) async => [
    for (final r in await db.query(
      'ag_mesaj',
      where: 'seq > ? AND (kime = ? OR kime = ? OR kimden = ?)',
      whereArgs: [sonra, 'grup', kullanici, kullanici],
      orderBy: 'seq',
      limit: 2000,
    ))
      AgMesaj.satirdan(r),
  ];

  Future<List<AgMesaj>> okundu(List<int> seqler, String kullanici) async {
    final l = <AgMesaj>[];
    for (final s in seqler) {
      final r = await db.query('ag_mesaj', where: 'seq = ?', whereArgs: [s], limit: 1);
      if (r.isEmpty) continue;
      final m = AgMesaj.satirdan(r.first);
      if (m.okuyanlar.add(kullanici)) {
        await db.update('ag_mesaj', {'okuyanlar': jsonEncode(m.okuyanlar.toList())}, where: 'seq = ?', whereArgs: [s]);
        l.add(m);
      }
    }
    return l;
  }

  // ---------- Dosyalar ----------

  static String guvenliAd(String ad) {
    final a = p.basename(ad).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return a.isEmpty ? 'dosya' : (a.length > 120 ? a.substring(a.length - 120) : a);
  }

  Future<String> dosyaKaydet(Stream<List<int>> veri, String ad, String yukleyen, {bool ortak = false}) async {
    final anahtar = yeniUuid();
    final hedef = File(p.join(dosyaKlasoru.path, anahtar));
    await dosyaKlasoru.create(recursive: true);
    final sink = hedef.openWrite();
    await sink.addStream(veri);
    await sink.close();
    await db.insert('ag_dosya', {
      'anahtar': anahtar,
      'ad': guvenliAd(ad),
      'boyut': await hedef.length(),
      'yukleyen': yukleyen,
      'zaman': DateTime.now().millisecondsSinceEpoch,
      'ortak': ortak ? 1 : 0,
    });
    return anahtar;
  }

  File? dosya(String anahtar) {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(anahtar)) return null;
    return File(p.join(dosyaKlasoru.path, anahtar));
  }

  File? medya(String ad) {
    if (ad.isEmpty || ad.contains('/') || ad.contains('\\') || ad.contains('..')) return null;
    return File(p.join(medyaKlasoru.path, ad));
  }

  Future<List<Map<String, Object?>>> ortakDosyalar() async => [
    for (final r in await db.query('ag_dosya', where: 'ortak = 1', orderBy: 'zaman DESC')) satirKopya(r),
  ];

  Future<void> ortakSil(String anahtar) async {
    await db.delete('ag_dosya', where: 'anahtar = ? AND ortak = 1', whereArgs: [anahtar]);
    final f = dosya(anahtar);
    if (f != null && await f.exists()) await f.delete();
  }
}
