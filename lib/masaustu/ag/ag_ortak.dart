import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

/// Ofis ağının sabitleri, tabloları ve ortak veri biçimleri.
class AgSabit {
  static const httpPort = 47820;
  static const udpPort = 47821;
  static const araMesaji = 'COMPASS_ARA';
  static const anaMesaji = 'COMPASS_ANA';

  /// Ofiste eşitlenen tablolar (ayar ve emsal her bilgisayarın kendisinde kalır).
  static const esitlenen = [
    'mulk',
    'musteri',
    'talep',
    'aktivite',
    'hatirlatici',
    'randevu',
    'degerleme',
    'ag_sorumlu',
    'ag_belge',
    'ag_komisyon',
    'ag_prim',
    'ag_prim_oran',
    'ag_musteri_konum',
    'ag_anahtar',
    'ag_hedef',
    'kira',
  ];

  /// Her bağlı bilgisayara ayrılan numara aralığı (kayıt numaraları çakışmasın).
  static const aralik = 1000000000;

  /// Kilidin kendiliğinden açılma süresi.
  static const kilitSuresi = Duration(minutes: 10);

  /// Bağlantısı kopan kişinin "çevrimdışı" görünme süresi.
  static const cevrimdisiSuresi = Duration(hours: 12);
}

/// Yetkiler ve hazır roller.
class Yetki {
  static const mulkDuzenle = 'mulk_duzenle';
  static const mulkSil = 'mulk_sil';
  static const musteriDuzenle = 'musteri_duzenle';
  static const musteriSil = 'musteri_sil';
  static const sadeceKendi = 'sadece_kendi';
  static const ajanda = 'ajanda';
  static const belgeler = 'belgeler';
  static const gelir = 'gelir';
  static const disaAktar = 'disa_aktar';
  static const degerleme = 'degerleme';
  static const topluMesaj = 'toplu_mesaj';
  static const sozlesme = 'sozlesme';
  static const komisyon = 'komisyon';
  static const kira = 'kira';
  static const yedek = 'yedek';
  static const gecmis = 'gecmis';

  /// Sonradan eklenen yetkiler: eski kayıtlarda yoksa, önceden onları kapsayan yetkiden alınır.
  static const _turetilen = {
    degerleme: mulkDuzenle,
    topluMesaj: mulkDuzenle,
    sozlesme: belgeler,
    komisyon: gelir,
    kira: mulkDuzenle,
    yedek: disaAktar,
    gecmis: mulkDuzenle,
  };

  static const hepsi = [
    mulkDuzenle,
    mulkSil,
    musteriDuzenle,
    musteriSil,
    sadeceKendi,
    ajanda,
    belgeler,
    gelir,
    disaAktar,
    degerleme,
    topluMesaj,
    sozlesme,
    komisyon,
    kira,
    yedek,
    gecmis,
  ];

  static const roller = ['yonetici', 'danisman', 'asistan'];

  static Map<String, bool> rol(String r) => switch (r) {
    'yonetici' => {for (final y in hepsi) y: y != sadeceKendi},
    'danisman' => {
      for (final y in hepsi)
        y: const [
          mulkDuzenle,
          musteriDuzenle,
          ajanda,
          belgeler,
          degerleme,
          topluMesaj,
          sozlesme,
          kira,
          gecmis,
        ].contains(y),
    },
    _ => {
      for (final y in hepsi) y: const [musteriDuzenle, ajanda].contains(y),
    },
  };

  /// Bir tabloya yazmak için gereken yetki (null: herkes yazabilir).
  static String? gerekli(String tablo, String islem) => switch (tablo) {
    'mulk' => islem == 'sil' ? mulkSil : mulkDuzenle,
    'degerleme' => degerleme,
    'musteri' => islem == 'sil' ? musteriSil : musteriDuzenle,
    'talep' || 'aktivite' || 'ag_musteri_konum' => musteriDuzenle,
    'randevu' || 'hatirlatici' => ajanda,
    'ag_komisyon' || 'ag_prim' => komisyon,
    'kira' => kira,
    _ => null,
  };

  static Map<String, bool> coz(String? json) {
    try {
      final m = jsonDecode(json ?? '{}') as Map<String, dynamic>;
      final y = {for (final e in m.entries) e.key: e.value == true};
      for (final e in _turetilen.entries) {
        if (!y.containsKey(e.key)) y[e.key] = y[e.value] == true;
      }
      return y;
    } catch (_) {
      return {};
    }
  }
}

/// Ofisteki bir kişinin görünür durumu.
class AgKisi {
  const AgKisi({required this.kullanici, required this.ad, required this.durum, this.neden = ''});
  final String kullanici, ad;

  /// cevrimici | cevrimdisi
  final String durum;

  /// tepside | uyku | cikti | baglanti
  final String neden;

  bool get cevrimici => durum == 'cevrimici';

  Map<String, Object?> toJson() => {'kullanici': kullanici, 'ad': ad, 'durum': durum, 'neden': neden};
  factory AgKisi.fromJson(Map<String, dynamic> j) => AgKisi(
    kullanici: j['kullanici'] as String? ?? '',
    ad: j['ad'] as String? ?? '',
    durum: j['durum'] as String? ?? 'cevrimdisi',
    neden: j['neden'] as String? ?? '',
  );
}

/// Mesaja eklenen dosya ve indirildiğinde gideceği yer.
class AgEk {
  const AgEk({
    required this.anahtar,
    required this.ad,
    required this.boyut,
    this.tablo = '',
    this.kayit = 0,
    this.bolum = 'belge',
  });
  final String anahtar, ad;
  final int boyut;

  /// mulk | musteri | '' (genel: Gelenler)
  final String tablo;
  final int kayit;

  /// belge | foto
  final String bolum;

  Map<String, Object?> toJson() => {
    'anahtar': anahtar,
    'ad': ad,
    'boyut': boyut,
    'tablo': tablo,
    'kayit': kayit,
    'bolum': bolum,
  };
  factory AgEk.fromJson(Map<String, dynamic> j) => AgEk(
    anahtar: j['anahtar'] as String? ?? '',
    ad: j['ad'] as String? ?? '',
    boyut: (j['boyut'] as num?)?.toInt() ?? 0,
    tablo: j['tablo'] as String? ?? '',
    kayit: (j['kayit'] as num?)?.toInt() ?? 0,
    bolum: j['bolum'] as String? ?? 'belge',
  );
}

/// Ofis içi mesaj (birebir ya da ofis grubu).
class AgMesaj {
  AgMesaj({
    required this.uuid,
    required this.kimden,
    required this.kime,
    required this.tur,
    required this.metin,
    required this.zaman,
    this.seq = 0,
    this.ekler = const [],
    Set<String>? okuyanlar,
    this.bekliyor = false,
  }) : okuyanlar = okuyanlar ?? <String>{};

  int seq;
  final String uuid, kimden;

  /// Kullanıcı adı ya da 'grup'.
  final String kime;

  /// mesaj | talimat | bilgi | atama
  final String tur;
  final String metin;
  final DateTime zaman;
  final List<AgEk> ekler;
  final Set<String> okuyanlar;

  /// Henüz ana bilgisayara ulaşmadı.
  bool bekliyor;

  bool get grup => kime == 'grup';

  /// Bu kişiyle olan konuşmanın anahtarı ('grup' ya da karşı kişinin adı).
  String konusma(String ben) => grup ? 'grup' : (kimden == ben ? kime : kimden);

  Map<String, Object?> toJson() => {
    'seq': seq,
    'uuid': uuid,
    'kimden': kimden,
    'kime': kime,
    'tur': tur,
    'metin': metin,
    'zaman': zaman.millisecondsSinceEpoch,
    'ekler': [for (final e in ekler) e.toJson()],
    'okuyanlar': okuyanlar.toList(),
  };

  factory AgMesaj.fromJson(Map<String, dynamic> j) => AgMesaj(
    seq: (j['seq'] as num?)?.toInt() ?? 0,
    uuid: j['uuid'] as String? ?? '',
    kimden: j['kimden'] as String? ?? '',
    kime: j['kime'] as String? ?? '',
    tur: j['tur'] as String? ?? 'mesaj',
    metin: j['metin'] as String? ?? '',
    zaman: DateTime.fromMillisecondsSinceEpoch((j['zaman'] as num?)?.toInt() ?? 0),
    ekler: [for (final e in (j['ekler'] as List? ?? const [])) AgEk.fromJson(Map<String, dynamic>.from(e as Map))],
    okuyanlar: {for (final o in (j['okuyanlar'] as List? ?? const [])) o as String},
  );

  Map<String, Object?> satir() => {
    'seq': seq,
    'uuid': uuid,
    'kimden': kimden,
    'kime': kime,
    'tur': tur,
    'metin': metin,
    'zaman': zaman.millisecondsSinceEpoch,
    'ekler': jsonEncode([for (final e in ekler) e.toJson()]),
    'okuyanlar': jsonEncode(okuyanlar.toList()),
    'bekliyor': bekliyor ? 1 : 0,
  };

  factory AgMesaj.satirdan(Map<String, Object?> r) => AgMesaj.fromJson({
    ...r,
    'ekler': jsonDecode(r['ekler'] as String? ?? '[]'),
    'okuyanlar': jsonDecode(r['okuyanlar'] as String? ?? '[]'),
  })..bekliyor = r['bekliyor'] == 1;
}

/// Bir kaydın geçmişindeki tek değişiklik.
class AgOlay {
  const AgOlay({
    required this.tablo,
    required this.kayit,
    required this.islem,
    required this.kim,
    required this.zaman,
    required this.fark,
  });
  final String tablo, islem, kim;
  final int kayit;
  final DateTime zaman;

  /// alan: [eski, yeni]
  final Map<String, List<Object?>> fark;

  Map<String, Object?> toJson() => {
    'tablo': tablo,
    'kayit': kayit,
    'islem': islem,
    'kim': kim,
    'zaman': zaman.millisecondsSinceEpoch,
    'fark': fark,
  };

  factory AgOlay.fromJson(Map<String, dynamic> j) => AgOlay(
    tablo: j['tablo'] as String? ?? '',
    kayit: (j['kayit'] as num?)?.toInt() ?? 0,
    islem: j['islem'] as String? ?? '',
    kim: j['kim'] as String? ?? '',
    zaman: DateTime.fromMillisecondsSinceEpoch((j['zaman'] as num?)?.toInt() ?? 0),
    fark: {
      for (final e in (j['fark'] as Map? ?? const {}).entries) e.key as String: List<Object?>.from(e.value as List),
    },
  );
}

/// Bilgisayarlar arası taşınan tek kayıt değişikliği.
class AgDegisim {
  const AgDegisim({
    required this.tablo,
    required this.id,
    required this.islem,
    required this.veri,
    required this.zaman,
    this.seq = 0,
    this.kim = '',
    this.olusturan = '',
  });
  final int seq;
  final String tablo;
  final int id;

  /// ekle | guncelle | sil
  final String islem;
  final Map<String, Object?>? veri;
  final int zaman;
  final String kim, olusturan;

  Map<String, Object?> toJson() => {
    'seq': seq,
    'tablo': tablo,
    'id': id,
    'islem': islem,
    'veri': veri,
    'zaman': zaman,
    'kim': kim,
    'olusturan': olusturan,
  };

  factory AgDegisim.fromJson(Map<String, dynamic> j) => AgDegisim(
    seq: (j['seq'] as num?)?.toInt() ?? 0,
    tablo: j['tablo'] as String,
    id: (j['id'] as num).toInt(),
    islem: j['islem'] as String,
    veri: j['veri'] == null ? null : Map<String, Object?>.from(j['veri'] as Map),
    zaman: (j['zaman'] as num?)?.toInt() ?? 0,
    kim: j['kim'] as String? ?? '',
    olusturan: j['olusturan'] as String? ?? '',
  );
}

String yeniUuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  return b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
}

/// Masaüstüne özel tabloları oluşturur (telefonun veritabanı sürümüne dokunmaz).
Future<void> agTablolariKur(Database db) async {
  const tablolar = [
    // Her kaydın son değişikliği: kim, ne zaman, ilk kim ekledi.
    'CREATE TABLE IF NOT EXISTS ag_surum(tablo TEXT NOT NULL, id INTEGER NOT NULL, zaman INTEGER, kim TEXT, olusturan TEXT, PRIMARY KEY(tablo, id))',
    // Bağlı bilgisayarda ana bilgisayara gitmeyi bekleyen değişiklikler.
    'CREATE TABLE IF NOT EXISTS ag_giden(seq INTEGER PRIMARY KEY AUTOINCREMENT, tablo TEXT, id INTEGER, islem TEXT, veri TEXT, zaman INTEGER)',
    // Ana bilgisayarda bütün değişikliklerin sırası.
    'CREATE TABLE IF NOT EXISTS ag_degisim(seq INTEGER PRIMARY KEY AUTOINCREMENT, tablo TEXT, id INTEGER, islem TEXT, veri TEXT, zaman INTEGER, kim TEXT, olusturan TEXT)',
    'CREATE TABLE IF NOT EXISTS ag_gecmis(no INTEGER PRIMARY KEY AUTOINCREMENT, tablo TEXT, kayit INTEGER, islem TEXT, kim TEXT, zaman INTEGER, fark TEXT)',
    'CREATE TABLE IF NOT EXISTS ag_kullanici(kullanici TEXT PRIMARY KEY, ad TEXT, tuz TEXT, ozet TEXT, rol TEXT, yetkiler TEXT, olusturma INTEGER, son_giris INTEGER)',
    // Ofis koduyla katılmak isteyen danışmanlar. durum: bekliyor | onay | red. gizli: isteği gönderenin anahtarının özeti.
    'CREATE TABLE IF NOT EXISTS ag_istek(no INTEGER PRIMARY KEY AUTOINCREMENT, kullanici TEXT, ad TEXT, tuz TEXT, ozet TEXT, cihaz TEXT, cihaz_ad TEXT, zaman INTEGER, durum TEXT, gizli TEXT)',
    'CREATE TABLE IF NOT EXISTS ag_cihaz(cihaz TEXT PRIMARY KEY, aralik INTEGER, ad TEXT)',
    'CREATE TABLE IF NOT EXISTS ag_oturum(token TEXT PRIMARY KEY, kullanici TEXT, cihaz TEXT, olusturma INTEGER)',
    'CREATE TABLE IF NOT EXISTS ag_mesaj(seq INTEGER PRIMARY KEY, uuid TEXT UNIQUE, kimden TEXT, kime TEXT, tur TEXT, metin TEXT, zaman INTEGER, ekler TEXT, okuyanlar TEXT, bekliyor INTEGER DEFAULT 0)',
    'CREATE TABLE IF NOT EXISTS ag_dosya(anahtar TEXT PRIMARY KEY, ad TEXT, boyut INTEGER, yukleyen TEXT, zaman INTEGER, ortak INTEGER DEFAULT 0)',
    'CREATE TABLE IF NOT EXISTS ag_gelen(no INTEGER PRIMARY KEY AUTOINCREMENT, ad TEXT, yol TEXT, gonderen TEXT, zaman INTEGER)',
    // Eşitlenen ofis tabloları: sorumlu ve kayda bağlı dosyalar.
    'CREATE TABLE IF NOT EXISTS ag_sorumlu(id INTEGER PRIMARY KEY, tablo TEXT, kayit INTEGER, kullanici TEXT, atayan TEXT, zaman INTEGER)',
    'CREATE TABLE IF NOT EXISTS ag_belge(id INTEGER PRIMARY KEY, tablo TEXT, kayit INTEGER, ad TEXT, anahtar TEXT, boyut INTEGER, gonderen TEXT, zaman INTEGER)',
    // Komisyon paylaşımı: numarası mülkün numarasıdır; ofisin payı kalan yüzdedir.
    'CREATE TABLE IF NOT EXISTS ag_komisyon(id INTEGER PRIMARY KEY, getiren TEXT, satan TEXT, getiren_pay REAL, satan_pay REAL)',
    // Prim: numarası mülkün numarasıdır. Eski sürümler bu tabloları tanımaz, atlar (sütun eklemek onları bozardı).
    'CREATE TABLE IF NOT EXISTS ag_prim(id INTEGER PRIMARY KEY, alici TEXT, satici TEXT, alici_bedel REAL, satici_bedel REAL, alici_oran REAL, satici_oran REAL, alici_binde INTEGER, satici_binde INTEGER)',
    // Yöneticinin danışmanla anlaştığı sabit oran.
    'CREATE TABLE IF NOT EXISTS ag_prim_oran(id INTEGER PRIMARY KEY, kullanici TEXT, oran REAL, binde INTEGER)',
    // Müşterinin haritadaki yeri. tur: arama (ev aradığı bölge) | adres. Telefona gitmez: müşteri tablosuna sütun
    // eklemek, eski sürüm telefonlarda müşterinin eşitlenmesini durdururdu.
    'CREATE TABLE IF NOT EXISTS ag_musteri_konum(id INTEGER PRIMARY KEY, musteri_id INTEGER, tur TEXT, enlem REAL, boylam REAL, yer TEXT)',
    'CREATE TABLE IF NOT EXISTS ag_anahtar(id INTEGER PRIMARY KEY, mulk_id INTEGER, kim TEXT, islem TEXT, zaman INTEGER)',
    'CREATE TABLE IF NOT EXISTS ag_hedef(id INTEGER PRIMARY KEY, kullanici TEXT, ay TEXT, portfoy INTEGER, satis INTEGER)',
  ];
  for (final t in tablolar) {
    await db.execute(t);
  }
}

/// Sorumlu kaydının numarası: kayıt numarası ve tablo birlikte (mülk 1, müşteri 2).
int sorumluNo(String tablo, int kayit) => kayit * 10 + (tablo == 'mulk' ? 1 : 2);

/// JSON içinde taşınabilir satır (SQLite değerleri zaten int/double/String/null).
Map<String, Object?> satirKopya(Map<String, Object?> r) => Map<String, Object?>.from(r);
