import 'theme.dart';
import 'l10n.dart';
import 'dart:convert';

import 'package:flutter/material.dart' show Color, Colors, IconData, Icons;
bool _b(Object? v) => v == 1 || v == true;
int _i(bool v) => v ? 1 : 0;
DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse(v as String);
double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Mülk türleri (kayıtta saklanan değer: görünen ad). Sıra seçim ekranındaki sıradır.
Map<String, String> get mulkTurleri => {
  'daire': L.t('models.daire'),
  'mustakil': L.t('models.mustakil_ev'),
  'villa': L.t('models.villa'),
  'isyeri': L.t('models.isyeri'),
  'otel': L.t('models.otel'),
  'depo': L.t('models.depo_fabrika'),
  'arsa': L.t('models.arsa'),
  'tarla': L.t('models.tarla_bag_bahce'),
};

/// Fiyat verileri üç ana grupta tutulur: konut ('daire'), ticari ('isyeri'), arazi ('arsa').
/// Diğer türler en yakın gruba bağlanır; bu yüzden onların devlet verisi tahmini yaklaşıktır.
String anaTur(String tur) {
  switch (tur) {
    case 'mustakil':
    case 'villa':
      return 'daire';
    case 'otel':
    case 'depo':
      return 'isyeri';
    case 'tarla':
      return 'arsa';
    default:
      return tur;
  }
}

/// Fotoğraf/video kategorileri. "Genel", kategori seçmeden eklenenlerin yeridir.
Map<String, String> get medyaTurleri => {'genel': L.t('models.genel'), 'ic': L.t('models.ic_mekan'), 'dis': L.t('models.dis_mekan')};

/// Bir mülkün fotoğrafı ya da videosu: cihazdaki dosya adı ve kategorisi ('genel', 'ic', 'dis').
class MedyaKaydi {
  const MedyaKaydi(this.ad, this.tur);
  final String ad;
  final String tur;

  Map<String, String> toMap() => {'ad': ad, 'tur': tur};
}

class Mulk {
  Mulk({
    this.id,
    this.baslik = '',
    this.tur = 'daire',
    this.islem = 'satilik',
    this.il = '',
    this.ilce = '',
    this.mahalle = '',
    this.sokak = '',
    List<MedyaKaydi>? fotolar,
    List<MedyaKaydi>? videolar,
    this.ada = '',
    this.parsel = '',
    this.enlem,
    this.boylam,
    this.m2 = 0,
    this.oda = 0,
    this.kat = 1,
    this.toplamKat,
    this.binaYasi = 0,
    this.asansor = false,
    this.otopark = false,
    this.fiyat = 0,
    this.durum = 'aktif',
    this.yetkiBitis,
    this.sahipMusteriId,
    this.notlar = '',
    this.kapanisFiyat,
    this.kapanisTarih,
    DateTime? olusturma,
    this.komisyonAnlasma,
    this.komisyonTahsil = 0,
    this.komisyonVade,
  })  : fotolar = fotolar ?? <MedyaKaydi>[],
        videolar = videolar ?? <MedyaKaydi>[],
        olusturma = olusturma ?? DateTime.now();

  int? id;
  String baslik;
  String tur; // daire, arsa, isyeri
  String islem; // satilik, kiralik
  String il, ilce, mahalle, sokak, ada, parsel;

  /// Fotoğraflar: cihazdaki dosya adı ve kategori (klasör: uygulama belgeleri/mulk_foto).
  List<MedyaKaydi> fotolar;

  /// Tanıtım videoları (süre sınırı yok; genel / iç mekan / dış mekan).
  List<MedyaKaydi> videolar;
  double? enlem, boylam;
  double m2;
  int oda;
  int kat;
  int? toplamKat;
  int binaYasi;
  bool asansor, otopark;
  double fiyat;
  String durum; // aktif, satildi, kiralandi, pasif
  DateTime? yetkiBitis;
  int? sahipMusteriId;
  String notlar;

  /// Gerçekleşen satış/kira bedeli. Emsal bankasının ana verisi.
  double? kapanisFiyat;
  DateTime? kapanisTarih;
  DateTime olusturma;

  /// Tahsilat: anlaşılan komisyon (boşsa Gelir ayarlarından tahmin), tahsil edilen tutar ve
  /// kalan ödemenin vadesi.
  double? komisyonAnlasma;
  double komisyonTahsil;
  DateTime? komisyonVade;

  bool get kapandi => durum == 'satildi' || durum == 'kiralandi';

  /// Arsa dışındaki türlerde bina bilgileri (oda, kat, yaş) anlamlıdır.
  bool get yapili => anaTur(tur) != 'arsa';

  /// Liste satırı için ölçü: "120 m² · 3 oda"; arsada yalnızca m².
  String get olcuMetni {
    final parts = <String>['${m2.toStringAsFixed(0)} m²'];
    if (yapili && oda > 0) parts.add(L.t('models.n_oda', {'n': oda}));
    return parts.join(' · ');
  }

  String get konum => [mahalle, ilce, il].where((e) => e.isNotEmpty).join(', ');

  /// Manzara notların içinde işaretli bir satır olarak durur. Ayrı sütun açılsaydı eski sürümdeki cihazlar
  /// eşitlemede mülkü yazamazdı; böyle yedekte ve eşitlemede kaybolmaz.
  static const manzaraIsareti = {'deniz': '≋', 'doga': '♣', 'sehir': '▦', 'yok': '○'};
  static final _manzaraSatiri = RegExp('^[${manzaraIsareti.values.join()}] .*\$\n?', multiLine: true);

  /// 'deniz', 'doga', 'sehir', 'yok'; girilmediyse boş.
  String get manzara {
    final i = _manzaraSatiri.stringMatch(notlar)?.substring(0, 1);
    for (final e in manzaraIsareti.entries) {
      if (e.value == i) return e.key;
    }
    return '';
  }

  set manzara(String v) {
    final i = manzaraIsareti[v], n = notMetni;
    notlar = i == null ? n : ['$i ${L.t('manzara.satir', {'m': L.t('manzara.$v')})}', if (n.isNotEmpty) n].join('\n');
  }

  /// Manzara satırı olmadan notlar.
  String get notMetni => notlar.replaceAll(_manzaraSatiri, '').trim();

  Map<String, Object?> toMap() => {
        'id': id,
        'baslik': baslik,
        'tur': tur,
        'islem': islem,
        'il': il,
        'ilce': ilce,
        'mahalle': mahalle,
        'sokak': sokak,
        'fotolar': jsonEncode([for (final f in fotolar) f.toMap()]),
        'videolar': jsonEncode([for (final v in videolar) v.toMap()]),
        'ada': ada,
        'parsel': parsel,
        'enlem': enlem,
        'boylam': boylam,
        'm2': m2,
        'oda': oda,
        'kat': kat,
        'toplam_kat': toplamKat,
        'bina_yasi': binaYasi,
        'asansor': _i(asansor),
        'otopark': _i(otopark),
        'fiyat': fiyat,
        'durum': durum,
        'yetki_bitis': yetkiBitis?.toIso8601String(),
        'sahip_musteri_id': sahipMusteriId,
        'notlar': notlar,
        'kapanis_fiyat': kapanisFiyat,
        'kapanis_tarih': kapanisTarih?.toIso8601String(),
        'olusturma': olusturma.toIso8601String(),
        'komisyon_anlasma': komisyonAnlasma,
        'komisyon_tahsil': komisyonTahsil,
        'komisyon_vade': komisyonVade?.toIso8601String(),
      };

  factory Mulk.fromMap(Map<String, Object?> m) => Mulk(
        id: m['id'] as int?,
        baslik: (m['baslik'] as String?) ?? '',
        tur: (m['tur'] as String?) ?? 'daire',
        islem: (m['islem'] as String?) ?? 'satilik',
        il: (m['il'] as String?) ?? '',
        ilce: (m['ilce'] as String?) ?? '',
        mahalle: (m['mahalle'] as String?) ?? '',
        sokak: (m['sokak'] as String?) ?? '',
        fotolar: _medyaCoz(m['fotolar']),
        videolar: _medyaCoz(m['videolar']),
        ada: (m['ada'] as String?) ?? '',
        parsel: (m['parsel'] as String?) ?? '',
        enlem: (m['enlem'] as num?)?.toDouble(),
        boylam: (m['boylam'] as num?)?.toDouble(),
        m2: _n(m['m2']),
        oda: (m['oda'] as int?) ?? 0,
        kat: (m['kat'] as int?) ?? 0,
        toplamKat: m['toplam_kat'] as int?,
        binaYasi: (m['bina_yasi'] as int?) ?? 0,
        asansor: _b(m['asansor']),
        otopark: _b(m['otopark']),
        fiyat: _n(m['fiyat']),
        durum: (m['durum'] as String?) ?? 'aktif',
        yetkiBitis: _d(m['yetki_bitis']),
        sahipMusteriId: m['sahip_musteri_id'] as int?,
        notlar: (m['notlar'] as String?) ?? '',
        kapanisFiyat: (m['kapanis_fiyat'] as num?)?.toDouble(),
        kapanisTarih: _d(m['kapanis_tarih']),
        olusturma: _d(m['olusturma']),
        komisyonAnlasma: (m['komisyon_anlasma'] as num?)?.toDouble(),
        komisyonTahsil: _n(m['komisyon_tahsil']),
        komisyonVade: _d(m['komisyon_vade']),
      );
}

Map<String, String> get musteriTurleri => {
  'alici': L.t('models.alici'),
  'kiraci': L.t('models.kiraci'),
  'satici': L.t('models.satici'),
};

Map<String, String> get asamalar => {
  'aday': L.t('models.aday'),
  'gosterim': L.t('models.gosterim'),
  'pazarlik': L.t('models.pazarlik'),
  'kapanis': L.t('models.kapanis'),
  'kayip': L.t('models.kayip'),
};

class Musteri {
  Musteri({
    this.id,
    this.ad = '',
    this.telefon = '',
    this.tur = 'alici',
    this.asama = 'aday',
    this.kaynak = '',
    this.notlar = '',
    this.dil = '',
    this.doviz = '',
    DateTime? olusturma,
  }) : olusturma = olusturma ?? DateTime.now();

  int? id;
  String ad, telefon, tur, asama, kaynak, notlar;

  /// Sunumların bu müşteriye hangi dilde ve dövizle hazırlanacağı (boş = varsayılan).
  String dil, doviz;
  DateTime olusturma;

  Map<String, Object?> toMap() => {
        'id': id,
        'ad': ad,
        'telefon': telefon,
        'tur': tur,
        'asama': asama,
        'kaynak': kaynak,
        'notlar': notlar,
        'dil': dil,
        'doviz': doviz,
        'olusturma': olusturma.toIso8601String(),
      };

  factory Musteri.fromMap(Map<String, Object?> m) => Musteri(
        id: m['id'] as int?,
        ad: (m['ad'] as String?) ?? '',
        telefon: (m['telefon'] as String?) ?? '',
        tur: (m['tur'] as String?) ?? 'alici',
        asama: (m['asama'] as String?) ?? 'aday',
        kaynak: (m['kaynak'] as String?) ?? '',
        notlar: (m['notlar'] as String?) ?? '',
        dil: (m['dil'] as String?) ?? '',
        doviz: (m['doviz'] as String?) ?? '',
        olusturma: _d(m['olusturma']),
      );
}

class Talep {
  Talep({
    this.id,
    required this.musteriId,
    this.islem = 'satilik',
    this.butceMin,
    this.butceMax,
    this.ilce = '',
    this.odaMin = 0,
    this.m2Min = 0,
    this.notlar = '',
  });

  int? id;
  int musteriId;
  String islem;
  double? butceMin, butceMax;
  String ilce;
  int odaMin;
  double m2Min;
  String notlar;

  Map<String, Object?> toMap() => {
        'id': id,
        'musteri_id': musteriId,
        'islem': islem,
        'butce_min': butceMin,
        'butce_max': butceMax,
        'ilce': ilce,
        'oda_min': odaMin,
        'm2_min': m2Min,
        'notlar': notlar,
      };

  factory Talep.fromMap(Map<String, Object?> m) => Talep(
        id: m['id'] as int?,
        musteriId: m['musteri_id'] as int,
        islem: (m['islem'] as String?) ?? 'satilik',
        butceMin: (m['butce_min'] as num?)?.toDouble(),
        butceMax: (m['butce_max'] as num?)?.toDouble(),
        ilce: (m['ilce'] as String?) ?? '',
        odaMin: (m['oda_min'] as int?) ?? 0,
        m2Min: _n(m['m2_min']),
        notlar: (m['notlar'] as String?) ?? '',
      );
}

class Aktivite {
  Aktivite({
    this.id,
    this.musteriId,
    this.mulkId,
    this.tur = 'not',
    DateTime? tarih,
    this.not = '',
  }) : tarih = tarih ?? DateTime.now();

  int? id;
  int? musteriId, mulkId;
  String tur; // arama, gosterim, teklif, not
  DateTime tarih;
  String not;

  Map<String, Object?> toMap() => {
        'id': id,
        'musteri_id': musteriId,
        'mulk_id': mulkId,
        'tur': tur,
        'tarih': tarih.toIso8601String(),
        'aciklama': not,
      };

  factory Aktivite.fromMap(Map<String, Object?> m) => Aktivite(
        id: m['id'] as int?,
        musteriId: m['musteri_id'] as int?,
        mulkId: m['mulk_id'] as int?,
        tur: (m['tur'] as String?) ?? 'not',
        tarih: _d(m['tarih']),
        not: (m['aciklama'] as String?) ?? '',
      );
}

class Hatirlatici {
  Hatirlatici({
    this.id,
    this.musteriId,
    this.mulkId,
    required this.zaman,
    this.metin = '',
    this.yapildi = false,
  });

  int? id;
  int? musteriId, mulkId;
  DateTime zaman;
  String metin;
  bool yapildi;

  Map<String, Object?> toMap() => {
        'id': id,
        'musteri_id': musteriId,
        'mulk_id': mulkId,
        'zaman': zaman.toIso8601String(),
        'metin': metin,
        'yapildi': _i(yapildi),
      };

  factory Hatirlatici.fromMap(Map<String, Object?> m) => Hatirlatici(
        id: m['id'] as int?,
        musteriId: m['musteri_id'] as int?,
        mulkId: m['mulk_id'] as int?,
        zaman: _d(m['zaman']) ?? DateTime.now(),
        metin: (m['metin'] as String?) ?? '',
        yapildi: _b(m['yapildi']),
      );
}

class DegerlemeKaydi {
  DegerlemeKaydi({
    this.id,
    this.mulkId,
    DateTime? tarih,
    required this.alt,
    required this.orta,
    required this.ust,
    required this.guven,
    this.aciklama = '',
  }) : tarih = tarih ?? DateTime.now();

  int? id;
  int? mulkId;
  DateTime tarih;
  double alt, orta, ust;
  int guven;
  String aciklama;

  Map<String, Object?> toMap() => {
        'id': id,
        'mulk_id': mulkId,
        'tarih': tarih.toIso8601String(),
        'alt': alt,
        'orta': orta,
        'ust': ust,
        'guven': guven,
        'aciklama': aciklama,
      };

  factory DegerlemeKaydi.fromMap(Map<String, Object?> m) => DegerlemeKaydi(
        id: m['id'] as int?,
        mulkId: m['mulk_id'] as int?,
        tarih: _d(m['tarih']),
        alt: _n(m['alt']),
        orta: _n(m['orta']),
        ust: _n(m['ust']),
        guven: (m['guven'] as int?) ?? 0,
        aciklama: (m['aciklama'] as String?) ?? '',
      );
}


/// Ajanda randevu türü: kod veritabanına yazılır, görünüm kodda tutulur.
class RandevuTuru {
  const RandevuTuru(this.kod, this.anahtar, this.simge, this._renk);
  final String kod;
  final String anahtar;

  /// Görünen ad, seçili dilde.
  String get ad => L.t(anahtar);
  final IconData simge;
  final Color _renk;

  /// Karanlık temada koyu tonlar okunur olsun diye beyaza doğru açılır.
  Color get renk {
    if (!Renk.koyu || _renk.computeLuminance() > 0.25) return _renk;
    return Color.lerp(_renk, Colors.white, 0.55)!;
  }

  static const gosterim = RandevuTuru('gosterim', 'models.gosterim', Icons.home_work_outlined, Color(0xFF1D3B6E));
  static const tapu = RandevuTuru('tapu', 'models.tapu_islemi', Icons.assignment_turned_in_outlined, Color(0xFFC8102E));
  static const gorusme = RandevuTuru('gorusme', 'models.gorusme', Icons.handshake_outlined, Color(0xFF3B6FB6));
  static const cekim = RandevuTuru('cekim', 'models.fotograf_cekimi', Icons.photo_camera_outlined, Color(0xFFB8892E));
  static const arama = RandevuTuru('arama', 'models.telefon', Icons.call_outlined, Color(0xFF5B6B82));
  static const diger = RandevuTuru('diger', 'models.diger', Icons.event_note_outlined, Color(0xFF8A97AB));

  static const liste = [gosterim, tapu, gorusme, cekim, arama, diger];

  static RandevuTuru bul(String kod) =>
      liste.firstWhere((t) => t.kod == kod, orElse: () => diger);
}

/// Ajandadaki tek kayıt. Hatırlatıcıdan farkı: başlangıç + süre ve tür vardır.
class Randevu {
  Randevu({
    this.id,
    this.tur = 'gosterim',
    this.baslik = '',
    required this.baslangic,
    this.sureDk = 60,
    this.musteriId,
    this.mulkId,
    this.yer = '',
    this.notlar = '',
    this.yapildi = false,
    this.hatirlatDk,
    this.ilgi = '',
    this.geriNot = '',
  });

  int? id;
  String tur;
  String baslik;
  DateTime baslangic;
  int sureDk;
  int? musteriId, mulkId;
  String yer, notlar;
  bool yapildi;

  /// Başlangıçtan kaç dakika önce bildirim gelsin; 0 = kapalı, null = Profil'deki varsayılan.
  int? hatirlatDk;

  /// Gösterim sonrası müşterinin ilgisi: sicak, ilik, soguk; boş = henüz kaydedilmedi.
  String ilgi;
  String geriNot;

  DateTime get bitis => baslangic.add(Duration(minutes: sureDk));
  RandevuTuru get turBilgi => RandevuTuru.bul(tur);

  /// Başlık boşsa türün adı gösterilir.
  String get gorunenBaslik => baslik.trim().isEmpty ? turBilgi.ad : baslik.trim();

  Map<String, Object?> toMap() => {
        'id': id,
        'tur': tur,
        'baslik': baslik,
        'baslangic': baslangic.toIso8601String(),
        'sure_dk': sureDk,
        'musteri_id': musteriId,
        'mulk_id': mulkId,
        'yer': yer,
        'notlar': notlar,
        'yapildi': _i(yapildi),
        'hatirlat_dk': hatirlatDk,
        'ilgi': ilgi,
        'geri_not': geriNot,
      };

  factory Randevu.fromMap(Map<String, Object?> m) => Randevu(
        id: m['id'] as int?,
        tur: (m['tur'] as String?) ?? 'diger',
        baslik: (m['baslik'] as String?) ?? '',
        baslangic: _d(m['baslangic']) ?? DateTime.now(),
        sureDk: (m['sure_dk'] as int?) ?? 60,
        musteriId: m['musteri_id'] as int?,
        mulkId: m['mulk_id'] as int?,
        yer: (m['yer'] as String?) ?? '',
        notlar: (m['notlar'] as String?) ?? '',
        yapildi: _b(m['yapildi']),
        hatirlatDk: m['hatirlat_dk'] as int?,
        ilgi: (m['ilgi'] as String?) ?? '',
        geriNot: (m['geri_not'] as String?) ?? '',
      );

  static bool ayniGun(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Verilen günün randevuları, saate göre sıralı.
  static List<Randevu> gunIcin(Iterable<Randevu> hepsi, DateTime gun) {
    final l = hepsi.where((r) => ayniGun(r.baslangic, gun)).toList()
      ..sort((a, b) => a.baslangic.compareTo(b.baslangic));
    return l;
  }

  /// Şu andan sonra biten ilk tamamlanmamış randevu (sürmekte olan dahil).
  static Randevu? siradaki(Iterable<Randevu> hepsi, DateTime simdi) {
    Randevu? en;
    for (final r in hepsi) {
      if (r.yapildi || !r.bitis.isAfter(simdi)) continue;
      if (en == null || r.baslangic.isBefore(en.baslangic)) en = r;
    }
    return en;
  }

  /// [simdi] ile aynı güne düşen, yapılmadı işaretli randevular (saati geçmiş olanlar dahil), saate göre.
  static List<Randevu> bugunBekleyenler(Iterable<Randevu> hepsi, DateTime simdi) {
    final l = [
      for (final r in hepsi)
        if (!r.yapildi &&
            r.baslangic.year == simdi.year &&
            r.baslangic.month == simdi.month &&
            r.baslangic.day == simdi.day)
          r
    ]..sort((a, b) => a.baslangic.compareTo(b.baslangic));
    return l;
  }
}

/// Veritabanındaki medya listesini okur. Eski kayıtlarda yalnızca dosya adı bulunur
/// (["a.jpg"]); onlar "genel" sayılır. Bozuk ya da boşsa boş liste döner.
List<MedyaKaydi> _medyaCoz(Object? ham) {
  if (ham is! String || ham.isEmpty) return <MedyaKaydi>[];
  try {
    final j = jsonDecode(ham);
    if (j is! List) return <MedyaKaydi>[];
    final liste = <MedyaKaydi>[];
    for (final e in j) {
      if (e is String && e.isNotEmpty) {
        liste.add(MedyaKaydi(e, 'genel'));
      } else if (e is Map && e['ad'] is String && (e['ad'] as String).isNotEmpty) {
        final t = e['tur'];
        liste.add(MedyaKaydi(e['ad'] as String, medyaTurleri.containsKey(t) ? t as String : 'genel'));
      }
    }
    return liste;
  } catch (_) {}
  return <MedyaKaydi>[];
}
