import 'l10n.dart';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'foto.dart';
import 'yedek_sifre.dart';

/// Yedeğin sürümü; ileride düzen değişirse eski yedekler yine okunabilsin diye saklanır.
const yedekSurumu = 1;

/// Yedek hatırlatması bu kadar gün sonra çıkar.
const yedekHatirlatmaGun = 14;

/// Yedek zip'inin içindeki klasör adı: iç mekan / dış mekan gibi.
String medyaKlasoru(String tur) => switch (tur) {
      'ic' => 'ic-mekan',
      'dis' => 'dis-mekan',
      _ => 'genel',
    };

/// "0012 - Başlık" biçiminde, dosya sistemine güvenli klasör adı.
/// Numara, aynı başlıklı kayıtların karışmamasını sağlar.
String yedekKlasorAdi(int id, String baslik, {String yedek = 'Kayıt'}) {
  var t = baslik
      .replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (t.isEmpty) t = yedek;
  if (t.length > 40) t = t.substring(0, 40).trim();
  // Nokta ile başlayan ya da biten adlar bazı sistemlerde sorun çıkarır.
  t = t.replaceAll(RegExp(r'^\.+|\.+$'), '').trim();
  if (t.isEmpty) t = yedek;
  return '${id.toString().padLeft(4, '0')} - $t';
}

/// Zip içindeki bir yolu açarken dışarı taşmasın diye denetler.
/// Güvenliyse düzgün (/ ile ayrılmış) yolu, değilse null döner.
String? yedekGuvenliYol(String ad) {
  final y = ad.replaceAll('\\', '/');
  if (y.isEmpty || y.startsWith('/') || y.contains(':')) return null;
  final parcalar = y.split('/').where((s) => s.isNotEmpty && s != '.').toList();
  if (parcalar.isEmpty || parcalar.contains('..')) return null;
  return parcalar.join('/');
}

/// Veritabanındaki fotoğraf/video sütununu (JSON metni) (dosya adı, tür) çiftlerine çevirir.
/// Eski sürümlerdeki yalnızca ad içeren kayıtlar "genel" sayılır; bozuk veri boş liste verir.
List<({String ad, String tur})> yedekMedyaCoz(Object? ham) {
  try {
    final Object? v = ham is String ? (ham.isEmpty ? <Object?>[] : jsonDecode(ham)) : ham;
    if (v is! List) return const [];
    final cikti = <({String ad, String tur})>[];
    for (final e in v) {
      if (e is String && e.isNotEmpty) {
        cikti.add((ad: e, tur: 'genel'));
      } else if (e is Map && e['ad'] is String && (e['ad'] as String).isNotEmpty) {
        final t = e['tur'];
        cikti.add((ad: e['ad'] as String, tur: (t == 'ic' || t == 'dis') ? t as String : 'genel'));
      }
    }
    return cikti;
  } catch (_) {
    return const [];
  }
}

/// "Son yedek: 3 gün önce" gibi kısa metin.
String yedekDurumMetni(DateTime? son, DateTime simdi) {
  if (son == null) return L.t('yedek.hic_yedek_alinmadi');
  final fark = simdi.difference(son);
  if (fark.inMinutes < 2) return L.t('yedek.son_yedek_az_once');
  if (fark.inHours < 1) return L.t('yedek.dakika_once', {'n': fark.inMinutes});
  if (fark.inDays < 1) return L.t('yedek.saat_once', {'n': fark.inHours});
  return L.t('yedek.gun_once', {'n': fark.inDays});
}

/// Bugün ekranında yedek uyarısı gösterilsin mi: veri var ve yedek yok ya da eski.
bool yedekHatirlatmaGerekli(DateTime? son, DateTime simdi, int kayitSayisi) {
  if (kayitSayisi <= 0) return false;
  if (son == null) return true;
  return simdi.difference(son).inDays >= yedekHatirlatmaGun;
}

/// Ücretsiz planda geri yükleme sonrası sınır aşılıyorsa kullanıcıya gösterilecek mesaj; yoksa null.
/// Yalnızca kapanmamış (satılmamış/kiralanmamış) mülkler sayılır, uygulamadaki kuralla aynı.
String? yedekSinirMesaji({
  required bool pro,
  required int mevcutAktifMulk,
  required int mevcutMusteri,
  required int yedekAktifMulk,
  required int yedekMusteri,
  required int mulkSiniri,
  required int musteriSiniri,
}) {
  if (pro) return null;
  final m = mevcutAktifMulk + yedekAktifMulk;
  final c = mevcutMusteri + yedekMusteri;
  if (m <= mulkSiniri && c <= musteriSiniri) return null;
  return L.t('yedek.geri_yukleme_siniri', {'m': m, 'c': c, 'ms': mulkSiniri, 'cs': musteriSiniri});
}

/// 1536 -> "1,5 KB" gibi okunur boyut.
String yedekBoyutMetni(int bayt) {
  if (bayt < 1024) return '$bayt B';
  final kb = bayt / 1024;
  if (kb < 1024) return '${L.sayi(kb, kb < 10 ? 1 : 0)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${L.sayi(mb, mb < 10 ? 1 : 0)} MB';
  return '${L.sayi(mb / 1024, 1)} GB';
}

class YedekSonuc {
  const YedekSonuc({
    required this.mulk,
    required this.musteri,
    required this.foto,
    required this.video,
    required this.eksik,
    this.dosya,
    this.boyut = 0,
  });

  final int mulk, musteri, foto, video;

  /// Telefonda bulunamayan (yedeğe ya da geri yüklemeye giremeyen) fotoğraf/video sayısı.
  final int eksik;
  final File? dosya;
  final int boyut;
}

/// Yedek zip'inin içeriği (geri yüklemeden önce kullanıcıya gösterilir).
class YedekOnizleme {
  YedekOnizleme(this.kok, this.gecici, this.mulkKlasorleri, this.musteriKlasorleri, this.tarih,
      {this.aktifMulk = 0});

  /// Açılmış yedeğin kök klasörü (yedek.json'ın bulunduğu yer).
  final Directory kok;

  /// Silinecek geçici klasör.
  final Directory gecici;
  final List<Directory> mulkKlasorleri, musteriKlasorleri;
  final DateTime? tarih;

  /// Yedekteki kapanmamış mülk sayısı (ücretsiz plan sınırı için).
  final int aktifMulk;

  int get mulk => mulkKlasorleri.length;
  int get musteri => musteriKlasorleri.length;

  Future<void> temizle() async {
    try {
      if (await gecici.exists()) await gecici.delete(recursive: true);
    } catch (_) {}
  }
}

class Yedek {
  static String _tarihMetni(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Map<int, List<Map<String, Object?>>> _grupla(List<Map<String, Object?>> satirlar, String anahtar) {
    final h = <int, List<Map<String, Object?>>>{};
    for (final r in satirlar) {
      final k = r[anahtar];
      if (k is int) h.putIfAbsent(k, () => []).add(Map<String, Object?>.from(r));
    }
    return h;
  }

  static String get _okubeni => L.t('yedek.okubeni');

  /// Telefondaki tüm fotoğraf ve videoların toplam boyutu (yedeğin yaklaşık büyüklüğü).
  static Future<int> medyaBoyutu(AppState s) async {
    var toplam = 0;
    for (final m in s.mulkler) {
      for (final f in m.fotolar) {
        toplam += await FotoDeposu.boyut(f.ad);
      }
      for (final v in m.videolar) {
        toplam += await FotoDeposu.boyut(v.ad);
      }
    }
    return toplam;
  }

  /// Tüm veriyi tek bir zip dosyasında toplar. Mülkler ve müşteriler ayrı klasörlerdedir.
  static Future<YedekSonuc> olustur(AppState s, {void Function(String)? ilerleme}) async {
    final simdi = DateTime.now();
    final kok = 'CompassPro-yedek-${_tarihMetni(simdi)}';
    final tmp = await getTemporaryDirectory();

    // Önceki yedek zip'lerini temizle (yer kaplamasın).
    try {
      await for (final e in tmp.list()) {
        if (e is File && p.basename(e.path).startsWith('CompassPro-yedek-')) {
          await e.delete();
        }
      }
    } catch (_) {}

    final zipYol = p.join(tmp.path, '$kok.zip');
    final enc = ZipFileEncoder();
    enc.create(zipYol);

    void yaz(String yol, String icerik) {
      final b = utf8.encode(icerik);
      enc.addArchiveFile(ArchiveFile('$kok/$yol', b.length, b));
    }

    String json(Object? v) => const JsonEncoder.withIndent('  ').convert(v);

    final db = s.db;
    final mulkler = await db.all('mulk', orderBy: 'id');
    final musteriler = await db.all('musteri', orderBy: 'id');
    final talepler = _grupla(await db.all('talep'), 'musteri_id');
    final aktiviteler = await db.all('aktivite');
    final hatirlaticilar = await db.all('hatirlatici');
    final degerlemeler = _grupla(await db.all('degerleme'), 'mulk_id');
    final emsaller = _grupla(await db.all('emsal'), 'mulk_id');
    final randevular = await db.all('randevu', orderBy: 'id');
    final kiralar = await db.all('kira', orderBy: 'id');

    // Bir kayıt müşteriye bağlıysa müşteri klasörüne, yalnızca mülke bağlıysa mülk klasörüne gider.
    final musteriAkt = _grupla(
        aktiviteler.where((r) => r['musteri_id'] is int).toList(), 'musteri_id');
    final mulkAkt = _grupla(
        aktiviteler.where((r) => r['musteri_id'] is! int && r['mulk_id'] is int).toList(), 'mulk_id');
    final musteriHat = _grupla(
        hatirlaticilar.where((r) => r['musteri_id'] is int).toList(), 'musteri_id');
    final mulkHat = _grupla(
        hatirlaticilar.where((r) => r['musteri_id'] is! int && r['mulk_id'] is int).toList(), 'mulk_id');
    final baglantisiz = {
      'aktiviteler': [
        for (final r in aktiviteler)
          if (r['musteri_id'] is! int && r['mulk_id'] is! int) r
      ],
      'hatirlaticilar': [
        for (final r in hatirlaticilar)
          if (r['musteri_id'] is! int && r['mulk_id'] is! int) r
      ],
    };

    var foto = 0, video = 0, eksik = 0;

    var sira = 0;
    for (final m in mulkler) {
      final id = m['id'] as int;
      sira++;
      ilerleme?.call(L.t('yedek.mulkler_ilerleme', {'i': sira, 'n': mulkler.length}));
      final klasor = 'mulkler/${yedekKlasorAdi(id, (m['baslik'] as String?) ?? '', yedek: 'Mülk')}';
      yaz('$klasor/mulk.json', json({
        'mulk': m,
        'degerlemeler': degerlemeler[id] ?? const [],
        'emsaller': emsaller[id] ?? const [],
        'aktiviteler': mulkAkt[id] ?? const [],
        'hatirlaticilar': mulkHat[id] ?? const [],
      }));
      for (final f in yedekMedyaCoz(m['fotolar'])) {
        final dosya = await FotoDeposu.dosya(f.ad);
        if (!await dosya.exists()) {
          eksik++;
          continue;
        }
        await enc.addFile(dosya, '$kok/$klasor/fotograflar/${medyaKlasoru(f.tur)}/${f.ad}', 0);
        foto++;
      }
      for (final v in yedekMedyaCoz(m['videolar'])) {
        final dosya = await FotoDeposu.dosya(v.ad);
        if (!await dosya.exists()) {
          eksik++;
          continue;
        }
        await enc.addFile(dosya, '$kok/$klasor/videolar/${medyaKlasoru(v.tur)}/${v.ad}', 0);
        video++;
      }
    }

    sira = 0;
    for (final m in musteriler) {
      final id = m['id'] as int;
      sira++;
      ilerleme?.call(L.t('yedek.musteriler_ilerleme', {'i': sira, 'n': musteriler.length}));
      final klasor = 'musteriler/${yedekKlasorAdi(id, (m['ad'] as String?) ?? '', yedek: 'Müşteri')}';
      yaz('$klasor/musteri.json', json({
        'musteri': m,
        'talepler': talepler[id] ?? const [],
        'aktiviteler': musteriAkt[id] ?? const [],
        'hatirlaticilar': musteriHat[id] ?? const [],
      }));
    }

    ilerleme?.call(L.t('yedek.ajanda_ve_ayarlar'));
    yaz('ajanda/randevular.json', json(randevular));
    yaz('ajanda/kiralar.json', json(kiralar));
    yaz('diger/baglantisiz-kayitlar.json', json(baglantisiz));
    yaz('profil.json', json({'ad': s.adSoyad, 'ofis': s.ofis, 'telefon': s.telefon}));
    yaz('yedek.json', json({
      'uygulama': L.t('yedek.compass_pro'),
      'yedek_surumu': yedekSurumu,
      'tarih': simdi.toIso8601String(),
      'mulk': mulkler.length,
      'musteri': musteriler.length,
      'randevu': randevular.length,
      'foto': foto,
      'video': video,
    }));
    yaz('OKUBENI.txt', _okubeni);

    ilerleme?.call(L.t('yedek.dosya_kapatiliyor'));
    // close() dosyayı diske yazıp kapatır; beklenmezse paylaşılan zip yarım kalabilir.
    await enc.close();

    // Anahtar varsa zip şifrelenir (.compass); yalnızca Compass Pro açabilir.
    var f = File(zipYol);
    if (YedekSifre.anahtarVar) {
      final sifreli = File(p.join(tmp.path, '$kok.${YedekSifre.uzanti}'));
      await YedekSifre.sifrele(f, sifreli);
      await f.delete();
      f = sifreli;
    }
    return YedekSonuc(
      mulk: mulkler.length,
      musteri: musteriler.length,
      foto: foto,
      video: video,
      eksik: eksik,
      dosya: f,
      boyut: await f.length(),
    );
  }

  /// Zip'i geçici klasöre açar ve içeriğini özetler. Bir Compass Pro yedeği değilse [FormatException] atar.
  static Future<YedekOnizleme> ac(File zip) async {
    final tmp = await getTemporaryDirectory();
    final gecici = Directory(p.join(tmp.path, 'yedek_ac_${DateTime.now().microsecondsSinceEpoch}'));
    await gecici.create(recursive: true);
    try {
      if (await YedekSifre.sifreliMi(zip)) {
        final cozulmus = File(p.join(gecici.path, '_yedek.zip'));
        await YedekSifre.coz(zip, cozulmus, hataMetni: L.t('yedek.dosya_acilamadi_bozuk_ya_da'));
        zip = cozulmus;
      }
      final girdi = InputFileStream(zip.path);
      try {
        final Archive arsiv;
        try {
          arsiv = ZipDecoder().decodeStream(girdi);
        } catch (_) {
          throw FormatException(L.t('yedek.dosya_acilamadi_bozuk_ya_da'));
        }
        // archive 4 bozuk dosyada hata vermeden boş arşiv döndürebiliyor.
        if (arsiv.files.isEmpty) throw FormatException(L.t('yedek.dosya_acilamadi_bozuk_ya_da'));
        for (final f in arsiv.files) {
          if (!f.isFile) continue;
          final yol = yedekGuvenliYol(f.name);
          if (yol == null) continue;
          final hedef = File(p.join(gecici.path, yol));
          await hedef.parent.create(recursive: true);
          final cikti = OutputFileStream(hedef.path);
          try {
            f.writeContent(cikti);
          } finally {
            await cikti.close();
          }
        }
      } finally {
        await girdi.close();
      }

      // yedek.json en fazla bir klasör derinliğinde olur.
      Directory? kok;
      if (await File(p.join(gecici.path, 'yedek.json')).exists()) {
        kok = gecici;
      } else {
        await for (final e in gecici.list()) {
          if (e is Directory && await File(p.join(e.path, 'yedek.json')).exists()) {
            kok = e;
            break;
          }
        }
      }
      if (kok == null) {
        throw FormatException(L.t('yedek.bu_dosya_bir_compass_pro'));
      }
      final bilgi = jsonDecode(await File(p.join(kok.path, 'yedek.json')).readAsString());
      if (bilgi is! Map || bilgi['uygulama'] != L.t('yedek.compass_pro')) {
        throw FormatException(L.t('yedek.bu_dosya_bir_compass_pro'));
      }
      final surum = bilgi['yedek_surumu'];
      if (surum is! int || surum > yedekSurumu) {
        throw FormatException(
            L.t('yedek.bu_yedek_uygulamanin_daha_yeni'));
      }

      Future<List<Directory>> altKlasorler(String ad, String dosya) async {
        final d = Directory(p.join(kok!.path, ad));
        if (!await d.exists()) return [];
        final liste = <Directory>[];
        await for (final e in d.list()) {
          if (e is Directory && await File(p.join(e.path, dosya)).exists()) liste.add(e);
        }
        liste.sort((a, b) => a.path.compareTo(b.path));
        return liste;
      }

      final mulkDizinleri = await altKlasorler('mulkler', 'mulk.json');
      var aktif = 0;
      for (final d in mulkDizinleri) {
        try {
          final j = jsonDecode(await File(p.join(d.path, 'mulk.json')).readAsString());
          final durum = (j is Map && j['mulk'] is Map) ? (j['mulk'] as Map)['durum'] : null;
          if (durum != 'satildi' && durum != 'kiralandi') aktif++;
        } catch (_) {
          throw FormatException(L.t('yedek.bozuk_mulk', {'dosya': p.basename(d.path)}));
        }
      }
      return YedekOnizleme(
        kok,
        gecici,
        mulkDizinleri,
        await altKlasorler('musteriler', 'musteri.json'),
        DateTime.tryParse((bilgi['tarih'] as String?) ?? ''),
        aktifMulk: aktif,
      );
    } catch (_) {
      try {
        await gecici.delete(recursive: true);
      } catch (_) {}
      rethrow;
    }
  }

  static Map<String, Object?> _satir(Object? ham) => Map<String, Object?>.from(ham as Map);

  static Future<Map<String, Object?>> _oku(File f) async =>
      _satir(jsonDecode(await f.readAsString()));

  /// Açılmış yedeği veritabanına ve fotoğraf klasörüne ekler. Mevcut kayıtlar silinmez;
  /// yedekteki her kayıt yeni numara alır, aralarındaki bağlar (müşteri-mülk-talep...) korunur.
  static Future<YedekSonuc> geriYukle(AppState s, YedekOnizleme o,
      {void Function(String)? ilerleme}) async {
    final musteriHarita = <int, int>{};
    final mulkHarita = <int, int>{};
    var foto = 0, video = 0, eksik = 0;
    var dosyaSayaci = 0;
    final kopyalananlar = <String>[]; // hata olursa silinecek dosyalar
    final musteriPaketleri = <Map<String, Object?>>[];
    final mulkPaketleri = <Map<String, Object?>>[];

    int? esle(Map<int, int> harita, Object? eski) => eski is int ? harita[eski] : null;

    // Dosyalar önce okunur: bozuk bir yedek veritabanına hiçbir şey eklemeden reddedilir.
    for (final d in o.musteriKlasorleri) {
      musteriPaketleri.add(await _oku(File(p.join(d.path, 'musteri.json'))));
    }
    for (final d in o.mulkKlasorleri) {
      mulkPaketleri.add(await _oku(File(p.join(d.path, 'mulk.json'))));
    }
    final randevuDosya = File(p.join(o.kok.path, 'ajanda', 'randevular.json'));
    final Object? randevular =
        await randevuDosya.exists() ? jsonDecode(await randevuDosya.readAsString()) : null;
    final kiraDosya = File(p.join(o.kok.path, 'ajanda', 'kiralar.json'));
    final Object? kiralar = await kiraDosya.exists() ? jsonDecode(await kiraDosya.readAsString()) : null;
    final digerDosya = File(p.join(o.kok.path, 'diger', 'baglantisiz-kayitlar.json'));
    final diger = await digerDosya.exists() ? await _oku(digerDosya) : const <String, Object?>{};

    final kok = await FotoDeposu.klasor();
    try {
      // Tek işlem (transaction): bir yerde hata olursa hiçbir kayıt eklenmemiş olur.
      await s.db.db.transaction((txn) async {
        Future<int> ekleSatir(String tablo, Map<String, Object?> r) =>
            txn.insert(tablo, Map<String, Object?>.from(r)..remove('id'));

        Future<List<Map<String, String>>> medyaKopyala(
            Directory mulkDizin, Object? ham, String altKlasor, bool videoMu) async {
          final yeniListe = <Map<String, String>>[];
          for (final m in yedekMedyaCoz(ham)) {
            final kaynak = File(p.join(mulkDizin.path, altKlasor, medyaKlasoru(m.tur), m.ad));
            if (!await kaynak.exists()) {
              eksik++;
              continue;
            }
            var uzanti = p.extension(m.ad).toLowerCase();
            if (uzanti.isEmpty || uzanti.length > 5) uzanti = videoMu ? '.mp4' : '.jpg';
            final yeniAd =
                '${videoMu ? 'video_' : ''}r${DateTime.now().microsecondsSinceEpoch}_${dosyaSayaci++}$uzanti';
            await kaynak.copy(p.join(kok.path, yeniAd));
            kopyalananlar.add(yeniAd);
            yeniListe.add({'ad': yeniAd, 'tur': m.tur});
            if (videoMu) {
              video++;
            } else {
              foto++;
            }
          }
          return yeniListe;
        }

        for (var i = 0; i < musteriPaketleri.length; i++) {
          ilerleme?.call(L.t('yedek.musteriler_ilerleme', {'i': i + 1, 'n': musteriPaketleri.length}));
          final satir = _satir(musteriPaketleri[i]['musteri']);
          final eski = satir['id'];
          final yeni = await ekleSatir('musteri', satir);
          if (eski is int) musteriHarita[eski] = yeni;
        }

        for (var i = 0; i < mulkPaketleri.length; i++) {
          ilerleme?.call(L.t('yedek.mulkler_ilerleme', {'i': i + 1, 'n': mulkPaketleri.length}));
          final d = o.mulkKlasorleri[i];
          final satir = _satir(mulkPaketleri[i]['mulk']);
          final eski = satir['id'];
          satir['sahip_musteri_id'] = esle(musteriHarita, satir['sahip_musteri_id']);
          satir['fotolar'] = jsonEncode(await medyaKopyala(d, satir['fotolar'], 'fotograflar', false));
          satir['videolar'] = jsonEncode(await medyaKopyala(d, satir['videolar'], 'videolar', true));
          // Eski 6. sürümden kalan tek video sütunu yeni kayıtta kullanılmaz.
          satir.remove('video');
          final yeni = await ekleSatir('mulk', satir);
          if (eski is int) mulkHarita[eski] = yeni;
        }

        ilerleme?.call(L.t('yedek.talepler_ve_gorusme_kayitlari'));
        Future<void> ekle(String tablo, Object? satirlar) async {
          if (satirlar is! List) return;
          for (final ham in satirlar) {
            final r = _satir(ham);
            if (r.containsKey('musteri_id')) r['musteri_id'] = esle(musteriHarita, r['musteri_id']);
            if (r.containsKey('mulk_id')) r['mulk_id'] = esle(mulkHarita, r['mulk_id']);
            // Talep müşterisiz anlamsız; eşlenemeyen talep atlanır.
            if (tablo == 'talep' && r['musteri_id'] == null) continue;
            await ekleSatir(tablo, r);
          }
        }

        for (final paket in musteriPaketleri) {
          await ekle('talep', paket['talepler']);
          await ekle('aktivite', paket['aktiviteler']);
          await ekle('hatirlatici', paket['hatirlaticilar']);
        }
        for (final paket in mulkPaketleri) {
          await ekle('degerleme', paket['degerlemeler']);
          await ekle('emsal', paket['emsaller']);
          await ekle('aktivite', paket['aktiviteler']);
          await ekle('hatirlatici', paket['hatirlaticilar']);
        }
        await ekle('randevu', randevular);
        await ekle('kira', kiralar);
        await ekle('aktivite', diger['aktiviteler']);
        await ekle('hatirlatici', diger['hatirlaticilar']);
      });
    } catch (_) {
      // Veritabanı geri alındı; kopyalanan dosyalar da yetim kalmasın.
      await FotoDeposu.silHepsini(kopyalananlar);
      rethrow;
    }

    // Profil bilgileri yalnızca boşsa doldurulur; kullanıcının güncel bilgisi ezilmez.
    final profilDosya = File(p.join(o.kok.path, 'profil.json'));
    if (await profilDosya.exists()) {
      try {
        final pr = await _oku(profilDosya);
        for (final k in ['ad', 'ofis', 'telefon']) {
          final mevcut = (s.ayar[k] ?? '').trim();
          final yeni = (pr[k] as String?) ?? '';
          if (mevcut.isEmpty && yeni.isNotEmpty) await s.setAyar(k, yeni);
        }
      } catch (_) {
        // Profil dosyası bozuksa kayıtlar yine de geri yüklenmiş olur.
      }
    }

    await s.load();
    return YedekSonuc(
      mulk: mulkPaketleri.length,
      musteri: musteriPaketleri.length,
      foto: foto,
      video: video,
      eksik: eksik,
    );
  }
}
