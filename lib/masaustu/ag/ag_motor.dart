import 'dart:async';
import '../../gunluk.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../app_state.dart';
import '../../db.dart' show DbKanca;
import '../../foto.dart';
import '../../l10n.dart';
import '../../models.dart';
import '../../tel/tel_esitleyici.dart';
import '../../tel/tel_sertifika.dart';
import '../../yedek.dart';
import '../drive/drive.dart';
import '../giris.dart' show Giris;
import '../kimlik.dart';
import '../tam_yedek.dart';
import 'ag_depo.dart';
import 'ag_ortak.dart';
import 'prim.dart';
import 'ag_sunucu.dart';
import 'ofis_kodu.dart';

/// Yetkisi olmayan bir işlem denendi.
/// Müşterinin haritadaki yeri: [tur] arama (ev aradığı bölge) ya da adres.
class MusteriKonumu {
  const MusteriKonumu(this.id, this.musteri, this.tur, this.enlem, this.boylam, this.yer);
  final int id, musteri;
  final String tur, yer;
  final double enlem, boylam;

  factory MusteriKonumu.satirdan(Map<String, Object?> r) => MusteriKonumu(
    r['id'] as int,
    (r['musteri_id'] as int?) ?? 0,
    r['tur'] == 'adres' ? 'adres' : 'arama',
    (r['enlem'] as num?)?.toDouble() ?? 0,
    (r['boylam'] as num?)?.toDouble() ?? 0,
    (r['yer'] as String?) ?? '',
  );
}

class YetkiYok implements Exception {
  const YetkiYok(this.yetki);
  final String yetki;
  @override
  String toString() => L.t('ag.yetki_yok');
}

/// Kullanıcı çakışma uyarısında vazgeçti.
class IslemIptal implements Exception {
  const IslemIptal();
}

/// Ağda bulunan ana bilgisayar.
class AgBulunan {
  const AgBulunan({required this.ofisId, required this.ad, required this.adres, required this.kisi});
  final String ofisId, ad, adres;
  final int kisi;
}

/// Ağda ana bilgisayar arar (UDP yayını); bulunanları döner.
Future<List<AgBulunan>> agAra({Duration sure = const Duration(milliseconds: 1500), int port = AgSabit.udpPort}) async {
  final bulunan = <String, AgBulunan>{};
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s?.receive();
      if (d == null) return;
      final p = utf8.decode(d.data, allowMalformed: true).split('|');
      if (p.length >= 4 && p[0] == AgSabit.anaMesaji) {
        final adres = '${d.address.address}:${p[3]}';
        bulunan[p[1]] = AgBulunan(
          ofisId: p[1],
          ad: p[2],
          adres: adres,
          kisi: int.tryParse(p.length > 4 ? p[4] : '') ?? 0,
        );
      }
    });
    final mesaj = utf8.encode(AgSabit.araMesaji);
    for (var i = 0; i < 3; i++) {
      s.send(mesaj, InternetAddress('255.255.255.255'), port);
      s.send(mesaj, InternetAddress.loopbackIPv4, port);
      await Future<void>.delayed(Duration(milliseconds: sure.inMilliseconds ~/ 3));
    }
  } catch (_) {
  } finally {
    s?.close();
  }
  return bulunan.values.toList();
}

/// Ofis ağının beyni: veritabanı kancası (yetki, çakışma, kayıt numarası, değişiklik kaydı),
/// ana bilgisayarda sunucu, bağlı bilgisayarda eşitleme döngüsü; mesajlar, kişiler, kilitler.
class AgMotor extends ChangeNotifier implements DbKanca {
  AgMotor();
  static final ornek = AgMotor();

  AppState? _s;
  AgDepo? depo;
  AgSunucu? sunucu;

  /// Dosya ve indirme klasörleri (testte değiştirilir).
  Directory? kokKlasor;

  /// Diyalog göstermek için masaüstü iskeletinin bağlamı.
  BuildContext? Function()? baglam;

  Timer? _dongu, _itme, _yedekSaati;
  WebSocket? _ws;
  bool bagli = false;
  bool _baglaniyor = false, _esitleniyor = false, _tekrar = false;

  /// Ana bilgisayar sunucusu açılamadıysa ya da oturum düştüyse.
  String hata = '';

  List<AgKisi> kisiler = [];
  Map<String, ({String kim, String ad})> kilitler = {};
  Map<String, String> adlar = {};
  List<AgMesaj> mesajlar = [];
  List<Map<String, Object?>> ortak = [];
  Map<String, String> _sorumlular = {};

  /// Mülk numarası › komisyon paylaşımı.
  Map<int, ({String getiren, String satan, double getirenPay, double satanPay})> komisyonlar = {};

  /// Mülk numarası › anahtar hareketleri (yeniden eskiye).
  Map<int, List<({String kim, String islem, DateTime zaman})>> anahtarlar = {};

  /// Mülk numarası › alıcı ve satıcı tarafıyla prim kaydı. Varsa eski [komisyonlar] kaydının yerine geçer.
  Map<int, Prim> primler = {};

  /// Kullanıcı › yöneticinin belirlediği sabit prim oranı.
  Map<String, ({int id, PrimOrani oran})> primOranlari = {};

  /// Haritaya atanmış müşteriler (tek bilgisayarda da çalışır).
  List<MusteriKonumu> musteriKonumlari = [];

  Future<void> _konumYenile() async {
    musteriKonumlari = [for (final r in await _db.query('ag_musteri_konum')) MusteriKonumu.satirdan(r)];
  }

  /// 'kullanıcı|YYYY-MM' › aylık hedef.
  Map<String, ({int id, int portfoy, int satis})> hedefler = {};
  Map<String, String> _olusturanlar = {};
  int bekleyen = 0;
  String _pencere = 'cevrimici';

  /// Gelen dosya bildirimi (ekranda zarf).
  final zarf = ValueNotifier<AgMesaj?>(null);

  final _eski = <String, Map<String, Object?>?>{};
  int _ofset = 0, _sayac = 0;

  Database get _db => _s!.db.db;
  Map<String, String> get _ayar => _s?.ayar ?? const {};

  String get mod => _ayar['ag_mod'] ?? '';
  bool get ana => mod == 'ana';
  bool get bagliMod => mod == 'bagli';
  bool get ofis => ana || bagliMod;
  bool get cevrimici => ana || bagli;
  String get ben => ana ? (_ayar['giris_kullanici'] ?? '') : (_ayar['ag_kullanici'] ?? '');
  String get benAd => ana ? (_ayar['ad']?.isNotEmpty == true ? _ayar['ad']! : ben) : (_ayar['ag_ad'] ?? ben);
  String get rol => ana ? 'yonetici' : (_ayar['ag_rol'] ?? 'danisman');
  bool get yonetici => !ofis || rol == 'yonetici';
  Map<String, bool> get yetkiler => Yetki.coz(_ayar['ag_yetkiler']);
  bool yetkili(String y) => !ofis || yonetici || yetkiler[y] == true;
  String get ofisAd => _ayar['ag_ofis_ad'] ?? '';
  String get _anaIz => _ayar['ag_ana_iz'] ?? '';

  /// Ana bilgisayar henüz güvenlik koduyla tanınmadı (şifresiz dönemden kalma bağlantı).
  bool get kodGerekli => bagliMod && _anaIz.isEmpty;

  /// Ana bilgisayarın "Ofis ağı" ekranında gösterdiği güvenlik kodu.
  String get guvenlikKodu => sunucu == null ? '' : TelSertifika.kod(sunucu!.kimlik.iz);
  String get anaAdres => _ayar['ag_ana_adres'] ?? '';
  String ad(String kullanici) => kullanici == ben ? benAd : (adlar[kullanici] ?? kullanici);

  int get okunmamis => mesajlar.where((m) => m.kimden != ben && !m.okuyanlar.contains(ben)).length;
  int okunmamisKonusma(String k) =>
      mesajlar.where((m) => m.konusma(ben) == k && m.kimden != ben && !m.okuyanlar.contains(ben)).length;

  Future<Directory> _klasor(String alt) async {
    final kok = kokKlasor ?? Directory(p.join((await getApplicationSupportDirectory()).path, 'ofis'));
    final d = Directory(p.join(kok.path, alt));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Ofisin paylaştığı dosyaların klasörü.
  Future<Directory> dosyaKlasoru() => _klasor('dosyalar');

  // ---------------- Başlatma ----------------

  /// Motoru başlatmadan veritabanını hazırlar (ilk açılış ekranı için).
  Future<void> hazirla(AppState s) async {
    _s = s;
    await agTablolariKur(s.db.db);
  }

  Future<void> baslat(AppState s) async {
    _s = s;
    await agTablolariKur(s.db.db);
    _otoYedekKur();
    if (ana) {
      if ((s.ayar['ag_ofis_id'] ?? '').isEmpty) await s.setAyar('ag_ofis_id', yeniUuid());
      if ((s.ayar['ag_ofis_ad'] ?? '').isEmpty) await s.setAyar('ag_ofis_ad', Platform.localHostname);
    }
    await durdur();
    if (!ofis) {
      _s?.db.kanca = null;
      await _konumYenile();
      notifyListeners();
      return;
    }
    await _numaraKur();
    _s!.db.kanca = this;
    await _yerelYenile();
    if (ana) {
      await _anaBaslat();
    } else {
      adlar = Map<String, String>.from(jsonDecode(_ayar['ag_adlar'] ?? '{}') as Map);
      bekleyen = await _bekleyenSay();
      _dongu?.cancel();
      _dongu = Timer.periodic(const Duration(seconds: 5), (_) => _baglan());
      unawaited(_baglan());
    }
    notifyListeners();
  }

  Future<void> durdur() async {
    _dongu?.cancel();
    _itme?.cancel();
    _dongu = null;
    await _ws?.close();
    _ws = null;
    bagli = false;
    await sunucu?.durdur();
    sunucu = null;
    depo = null;
    _s?.db.kanca = null;
    kisiler = [];
    kilitler = {};
  }

  /// Bu bilgisayarın kayıt numarası aralığı: ana 0'dan, bağlı bilgisayar k × 1 milyar'dan başlar.
  Future<void> _numaraKur() async {
    final k = ana ? 0 : (int.tryParse(_ayar['ag_aralik'] ?? '') ?? 1);
    _ofset = k * AgSabit.aralik;
    var enBuyuk = 0;
    for (final t in [...AgSabit.esitlenen.where((t) => t != 'ag_sorumlu' && t != 'ag_komisyon' && t != 'ag_prim')]) {
      final r = await _db.rawQuery('SELECT MAX(id) AS m FROM $t WHERE id > ? AND id < ?', [
        _ofset,
        _ofset + AgSabit.aralik,
      ]);
      final m = (r.first['m'] as int?) ?? 0;
      if (m > enBuyuk) enBuyuk = m;
    }
    final r = await _db.rawQuery('SELECT MAX(id) AS m FROM ag_surum WHERE tablo NOT IN (?, ?, ?) AND id > ? AND id < ?', [
      'ag_sorumlu',
      'ag_komisyon',
      'ag_prim',
      _ofset,
      _ofset + AgSabit.aralik,
    ]);
    final m = (r.first['m'] as int?) ?? 0;
    if (m > enBuyuk) enBuyuk = m;
    _sayac = enBuyuk == 0 ? 0 : enBuyuk - _ofset;
  }

  Future<void> _anaBaslat() async {
    final s = _s!;
    final (kimlik, yeni) = await kimlikGetir(s, 'ag');
    // Eski oturumlar şifresiz bağlantı döneminde ağda açık gitmiş olabilir: herkes yeniden giriş yapar.
    if (yeni) await _db.delete('ag_oturum');
    depo = AgDepo(
      _db,
      await _klasor('dosyalar'),
      await FotoDeposu.klasor(),
      yonetici:
          () => (
            kullanici: s.ayar['giris_kullanici'] ?? 'yonetici',
            ad: (s.ayar['ad']?.isNotEmpty == true) ? s.ayar['ad']! : (s.ayar['giris_kullanici'] ?? ''),
            tuz: s.ayar['giris_tuz'] ?? '',
            ozet: s.ayar['giris_ozet'] ?? '',
          ),
    );
    if (OfisKodu.ofis(s).isEmpty) await OfisKodu.ofisYenile(s);
    sunucu = AgSunucu(
      kodlar: KodDenetimi((tur) => OfisKodu.gizli(s, tur)),
      onIstek: () => unawaited(istekleriYenile()),
      tasima: _Tasima(this),
      depo: depo!,
      kimlik: kimlik,
      ofisId: _ayar['ag_ofis_id'] ?? '',
      ofisAd: ofisAd.isEmpty ? Platform.localHostname : ofisAd,
      port: int.tryParse(_ayar['ag_port'] ?? '') ?? AgSabit.httpPort,
      onDegisim: () async {
        if (_s != s) return;
        await s.load();
        await _yerelYenile();
        notifyListeners();
        await dagit();
      },
      onMesaj: (m, yeni) => _mesajGeldi(m),
      onCanli: () async {
        final su = sunucu, de = depo;
        if (su == null || de == null) return;
        kisiler = (await su.kisiler()).where((k) => k.kullanici != ben).toList();
        kilitler = {
          for (final k in su.kilitler()) k['anahtar'] as String: (kim: k['kim'] as String, ad: k['ad'] as String),
        };
        ortak = await de.ortakDosyalar();
        notifyListeners();
      },
    );
    sunucu!.yedekHata = yedekHata;
    try {
      await sunucu!.baslat();
      hata = '';
      Gunluk.yaz('OFİS AĞI port ${sunucu!.port}');
    } catch (e) {
      hata = 'port';
      Gunluk.yaz('OFİS AĞI açılamadı: $e');
    }
    sunucu!.anaDurum = _pencere;
    mesajlar = await depo!.mesajlar(0, ben);
    await _adlariYenile();
    ortak = await depo!.ortakDosyalar();
    await istekleriYenile();
  }

  Future<void> _adlariYenile() async {
    if (ana) {
      adlar = {for (final k in await depo!.kullanicilar()) k['kullanici'] as String: (k['ad'] as String?) ?? ''};
    } else {
      final c = await _istek('GET', '/kullanicilar');
      if (c.$1 != 200) return;
      adlar = {for (final k in (c.$2['liste'] as List)) k['kullanici'] as String: (k['ad'] as String?) ?? ''};
      await _s!.setAyar('ag_adlar', jsonEncode(adlar));
    }
  }

  /// Sorumlu ve "ilk kim ekledi" bilgisi (ekranlar için bellekte).
  Future<void> _yerelYenile() async {
    _sorumlular = {
      for (final r in await _db.query('ag_sorumlu')) '${r['tablo']}:${r['kayit']}': (r['kullanici'] as String?) ?? '',
    };
    _olusturanlar = {
      for (final r in await _db.query('ag_surum', columns: ['tablo', 'id', 'olusturan']))
        '${r['tablo']}:${r['id']}': (r['olusturan'] as String?) ?? '',
    };
    komisyonlar = {
      for (final r in await _db.query('ag_komisyon'))
        r['id'] as int: (
          getiren: (r['getiren'] as String?) ?? '',
          satan: (r['satan'] as String?) ?? '',
          getirenPay: (r['getiren_pay'] as num?)?.toDouble() ?? 0,
          satanPay: (r['satan_pay'] as num?)?.toDouble() ?? 0,
        ),
    };
    await _konumYenile();
    primler = {for (final r in await _db.query('ag_prim')) r['id'] as int: Prim.satirdan(r)};
    primOranlari = {
      for (final r in await _db.query('ag_prim_oran'))
        (r['kullanici'] as String?) ?? '': (
          id: r['id'] as int,
          oran: PrimOrani((r['oran'] as num?)?.toDouble() ?? 0, binde: r['binde'] == 1),
        ),
    };
    final an = <int, List<({String kim, String islem, DateTime zaman})>>{};
    for (final r in await _db.query('ag_anahtar', orderBy: 'zaman DESC')) {
      (an[r['mulk_id'] as int] ??= []).add((
        kim: (r['kim'] as String?) ?? '',
        islem: (r['islem'] as String?) ?? '',
        zaman: DateTime.fromMillisecondsSinceEpoch((r['zaman'] as int?) ?? 0),
      ));
    }
    anahtarlar = an;
    hedefler = {
      for (final r in await _db.query('ag_hedef'))
        '${r['kullanici']}|${r['ay']}': (
          id: r['id'] as int,
          portfoy: (r['portfoy'] as int?) ?? 0,
          satis: (r['satis'] as int?) ?? 0,
        ),
    };
    if (!ana) {
      mesajlar = [for (final r in await _db.query('ag_mesaj', orderBy: 'zaman')) AgMesaj.satirdan(r)];
    }
  }

  Future<int> _bekleyenSay() async {
    final r = await _db.rawQuery('SELECT COUNT(*) AS c FROM ag_giden');
    return (r.first['c'] as int?) ?? 0;
  }

  // ---------------- Kipler ----------------

  Future<void> anaKur() async {
    final s = _s!;
    await s.setAyar('ag_mod', 'ana');
    await baslat(s);
  }

  Future<void> tekKur() async {
    final s = _s!;
    await s.setAyar('ag_mod', 'tek');
    await baslat(s);
  }

  /// Ofisteki ana bilgisayara ilk kez bağlanır. [iz]: kullanıcının güvenlik kodunu onayladığı sertifika;
  /// tutmayan bilgisayara şifre gönderilmez. Hata anahtarı ya da null döner.
  Future<String?> baglan(String adres, String kullanici, String sifre, {required String iz}) async {
    final s = _s!;
    if ((s.ayar['ag_cihaz'] ?? '').isEmpty) await s.setAyar('ag_cihaz', yeniUuid());
    final c = await _ham(
      'POST',
      adres,
      '/giris',
      json: {'kullanici': kullanici, 'sifre': sifre, 'cihaz': s.ayar['ag_cihaz'], 'cihazAd': Platform.localHostname},
      iz: iz,
    );
    if (c.$1 == 401) return 'hatali';
    if (c.$1 != 200) return 'ulasilamadi';
    final tuz = Giris.tuzUret();
    return _oturumKur(c.$2, adres, iz, tuz, Giris.ozet(sifre, tuz));
  }

  /// Ana bilgisayarın verdiği oturumla bu bilgisayarı ofise bağlar. Hata anahtarı ya da null döner.
  Future<String?> _oturumKur(Map<String, dynamic> j, String adres, String iz, String tuz, String ozet) async {
    final s = _s!;
    final yeniOfis = s.ayar['ag_ofis_id'] != j['ofisId'] || s.ayar['ag_mod'] != 'bagli';
    telefonAyrildi = false;
    int? yedekAni;
    if (yeniOfis && (yedekAni = await _katilmaYedegi()) == null) return 'yedek';
    await durdur();
    if (yedekAni != null && !await _yerelVeriyiTemizle(yedekAni)) {
      await baslat(s);
      return 'yedek';
    }
    await s.setAyar('ag_ana_adres', adres);
    await s.setAyar('ag_ana_iz', iz);
    await s.setAyar('ag_token', j['token'] as String);
    await s.setAyar('ag_kullanici', j['kullanici'] as String);
    await s.setAyar('ag_ad', j['ad'] as String? ?? '');
    await s.setAyar('ag_rol', j['rol'] as String? ?? 'danisman');
    await s.setAyar('ag_yetkiler', jsonEncode(j['yetkiler'] ?? {}));
    await s.setAyar('ag_aralik', '${j['aralik']}');
    await s.setAyar('ag_ofis_id', j['ofisId'] as String);
    await s.setAyar('ag_ofis_ad', j['ofisAd'] as String? ?? '');
    await s.setAyar('ag_sifre_tuz', tuz);
    await s.setAyar('ag_sifre_ozet', ozet);
    if (yeniOfis) {
      await s.setAyar('ag_son_seq', '0');
      await s.setAyar('ag_tam', '0');
    }
    await s.setAyar('ag_mod', 'bagli');
    await baslat(s);
    return null;
  }

  // ---------------- Ofis koduyla katılma ----------------

  /// Yöneticinin onayını bekleyen danışmanlar (yalnızca yöneticide dolar).
  List<KatilmaIstegi> istekler = [];

  Future<void> istekleriYenile() async {
    if (ana) {
      istekler = await depo?.istekler() ?? [];
    } else if (bagliMod && yonetici) {
      final c = await _istek('GET', '/istekler');
      if (c.$1 != 200) return;
      istekler = [
        for (final i in c.$2['liste'] as List) KatilmaIstegi.satirdan(Map<String, Object?>.from(i as Map)),
      ];
    } else {
      istekler = [];
    }
    notifyListeners();
  }

  /// null (tamam) | yok | var | ulasilamadi
  Future<String?> istekKarar(int no, bool onay) async {
    String? r;
    if (ana) {
      r = await depo!.istekKarar(no, onay);
      sunucu?.istekYayini();
    } else {
      final c = await _istek('POST', '/istek-karar', json: {'no': no, 'onay': onay});
      r = c.$1 == 200 ? c.$2['sonuc'] as String? : 'ulasilamadi';
    }
    await istekleriYenile();
    if (onay && r == null) {
      await _adlariYenile();
      sunucu?.yetkiDegisti();
      notifyListeners();
    }
    return r;
  }

  /// Kodu ana makineye kanıtlar, ana makinenin de aynı kodu bildiğini doğrular. Kod ağdan geçmez.
  /// hata: kod | bekle:<saniye> | ulasilamadi | yok (ana makine kodu tanımıyor, eski sürüm).
  Future<({String? hata, String izin, String iz, String ofisAd, String ofisId})> _kodKanitla(
    String adres,
    String tur,
    String kod,
  ) async {
    ({String? hata, String izin, String iz, String ofisAd, String ofisId}) son(String h) =>
        (hata: h, izin: '', iz: '', ofisAd: '', ofisId: '');
    final iz = await TelSertifika.izAl(adres);
    if (iz == null) return son('ulasilamadi');
    final ben = Giris.tuzUret();
    final a = await _ham('POST', adres, '/kod-sor', json: {'tur': tur, 'istemci': ben}, iz: iz);
    if (a.$1 == 401 || a.$1 == 404) return son('yok');
    if (a.$1 != 200) return son('ulasilamadi');
    if (a.$2['bekle'] != null) return son('bekle:${a.$2['bekle']}');
    final soru = a.$2['soru'] as String, ozet = Giris.ozet(OfisKodu.duz(kod), a.$2['tuz'] as String);
    final b = await _ham(
      'POST',
      adres,
      '/kod-dogrula',
      json: {'soru': soru, 'kanit': OfisKodu.kanit(ozet, 'baglanan', tur, ben, soru, iz)},
      iz: iz,
    );
    if (b.$1 == 401) return son('kod');
    if (b.$1 != 200) return son('ulasilamadi');
    if (!OfisKodu.esit(b.$2['kanit'] as String? ?? '', OfisKodu.kanit(ozet, 'ana', tur, ben, soru, iz))) {
      return son('kod');
    }
    return (
      hata: null,
      izin: b.$2['izin'] as String,
      iz: iz,
      ofisAd: a.$2['ofisAd'] as String? ?? '',
      ofisId: a.$2['ofisId'] as String? ?? '',
    );
  }

  Future<String> _cihazNo() async {
    final s = _s!;
    if ((s.ayar['ag_cihaz'] ?? '').isEmpty) await s.setAyar('ag_cihaz', yeniUuid());
    return s.ayar['ag_cihaz']!;
  }

  /// Danışman olarak katılma isteği gönderir; parolanın kendisi değil özeti gider.
  /// null (gönderildi) ya da kod | bekle:<sn> | yok | var | dolu | eksik | ulasilamadi.
  Future<String?> katil(String adres, String kod, String ad, String kullanici, String sifre) async {
    final s = _s!;
    final k = await _kodKanitla(adres, 'ofis', kod);
    if (k.hata != null) return k.hata;
    final tuz = Giris.tuzUret(), ozet = Giris.ozet(sifre, tuz), gizli = Giris.tuzUret() + Giris.tuzUret();
    final c = await _ham(
      'POST',
      adres,
      '/katil',
      json: {
        'izin': k.izin,
        'ad': ad,
        'kullanici': kullanici,
        'tuz': tuz,
        'ozet': ozet,
        'gizli': gizli,
        'cihaz': await _cihazNo(),
        'cihazAd': Platform.localHostname,
      },
      iz: k.iz,
    );
    if (c.$1 != 200) return 'ulasilamadi';
    if (c.$2['hata'] != null) return c.$2['hata'] as String;
    await s.setAyar(
      'ag_katil',
      jsonEncode({
        'adres': adres,
        'iz': k.iz,
        'ofisId': k.ofisId,
        'ofisAd': k.ofisAd,
        'ad': ad.trim(),
        'gizli': gizli,
        'tuz': tuz,
        'ozet': ozet,
      }),
    );
    await s.setAyar('ag_mod', 'bekliyor');
    return null;
  }

  /// Gönderilmiş katılma isteği (ofisAd, ad); yoksa null.
  Map<String, dynamic>? get katilma {
    try {
      final j = jsonDecode(_ayar['ag_katil'] ?? '');
      return j is Map ? Map<String, dynamic>.from(j) : null;
    } catch (_) {
      return null;
    }
  }

  /// bekliyor | ulasilamadi | red | yok | yedek | onay (bağlandı)
  Future<String> katilDurum() async {
    final s = _s!, k = katilma;
    if (k == null) return 'yok';
    var adres = k['adres'] as String;
    Future<(int, Map<String, dynamic>)> sor() => _ham(
      'POST',
      adres,
      '/katil-durum',
      json: {'gizli': k['gizli']},
      iz: k['iz'] as String,
      sure: const Duration(seconds: 4),
    );
    var c = await sor();
    if (c.$1 != 200) {
      final b = (await agAra()).where((x) => x.ofisId == k['ofisId'] && x.adres != adres).firstOrNull;
      if (b == null) return 'ulasilamadi';
      adres = b.adres;
      c = await sor();
      if (c.$1 != 200) return 'ulasilamadi';
      await s.setAyar('ag_katil', jsonEncode({...k, 'adres': adres}));
    }
    final d = c.$2['durum'] as String? ?? 'yok';
    if (d != 'onay') return d;
    final h = await _oturumKur(c.$2, adres, k['iz'] as String, k['tuz'] as String, k['ozet'] as String);
    if (h != null) return h;
    await s.setAyar('ag_katil', '');
    return 'onay';
  }

  Future<void> katilmaktanVazgec() async {
    await _s!.setAyar('ag_katil', '');
    await _s!.setAyar('ag_mod', '');
  }

  // ---------------- Ana makineyi yönetici koduyla kurma ----------------

  /// Ofisi [adres]teki bilgisayardan bu bilgisayara taşır; o bilgisayar buna bağlanır.
  /// null (tamam) ya da kod | bekle:<sn> | yok | ulasilamadi | yedek (açılamadı) | degisti (kayıt girilip duruyor).
  Future<String?> ofisiTasi(String adres, String kod, {void Function(String adim, double oran)? ilerleme}) async {
    final s = _s!;
    final tmp = await (await getTemporaryDirectory()).createTemp('tasima_');
    try {
      for (var deneme = 0; deneme < 3; deneme++) {
        final k = await _kodKanitla(adres, 'yonetici', kod);
        if (k.hata != null) return k.hata;
        ilerleme?.call('hazir', 0);
        final h = await _ham(
          'POST',
          adres,
          '/tasi',
          json: {'izin': k.izin},
          iz: k.iz,
          sure: const Duration(minutes: 30),
        );
        if (h.$1 != 200) return 'ulasilamadi';
        final boyut = (h.$2['boyut'] as num).toInt(), anahtar = h.$2['anahtar'] as String;
        final f = File(p.join(tmp.path, 'ofis$deneme.${TamYedek.uzanti}'));
        if (!await _tasimaIndir(adres, k.iz, anahtar, f, boyut, (o) => ilerleme?.call('indir', o))) return 'ulasilamadi';
        ilerleme?.call('yaz', 1);
        final AcikYedek y;
        try {
          y = await TamYedek.ac(f);
        } on TamYedekHata {
          return 'yedek';
        }
        try {
          await geriYukle(y);
        } catch (e) {
          Gunluk.yaz('TAŞIMA yazılamadı HATA $e');
          await _tasimadanDon();
          return 'yedek';
        } finally {
          await y.temizle();
        }
        final o = await depo?.oturumAc(
          s.ayar['giris_kullanici'] ?? '',
          h.$2['cihaz'] as String? ?? yeniUuid(),
          h.$2['cihazAd'] as String? ?? '',
        );
        if (sunucu == null || !sunucu!.calisiyor || o == null) {
          await _tasimadanDon();
          return 'yedek';
        }
        final b = await _ham(
          'POST',
          adres,
          '/tasindi',
          json: {'anahtar': anahtar, 'sira': h.$2['sira'], 'port': sunucu!.port, 'token': o.$1, 'aralik': o.$3},
          iz: k.iz,
          sure: const Duration(seconds: 20),
        );
        final sonuc = b.$2['sonuc'];
        if (b.$1 == 200 && sonuc == 'degisti') {
          await _tasimadanDon();
          continue;
        }
        // Cevap yolda kaybolduysa: eski ana makine devrettiyse artık cevap vermez.
        if (b.$1 != 200 && (await _ham('GET', adres, '/durum', iz: k.iz)).$1 == 200) {
          await _tasimadanDon();
          return 'ulasilamadi';
        }
        await s.setAyar('ag_gecici', '');
        return null;
      }
      return 'degisti';
    } finally {
      try {
        await tmp.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Taşıma yarıda kaldı: ofis hâlâ eski ana makinede, burası ana makine olarak çalışmasın.
  Future<void> _tasimadanDon() async {
    await durdur();
    await _s!.setAyar('ag_mod', '');
  }

  Future<bool> _tasimaIndir(
    String adres,
    String iz,
    String anahtar,
    File hedef,
    int boyut,
    void Function(double) ilerleme,
  ) async {
    IOSink? sink;
    try {
      final r = await _istemci(iz).postUrl(Uri.parse('https://$adres/tasi-dosya'));
      r.headers.contentType = ContentType.json;
      r.write(jsonEncode({'anahtar': anahtar}));
      final c = await r.close().timeout(const Duration(seconds: 30));
      if (c.statusCode != 200) return false;
      sink = hedef.openWrite();
      var n = 0;
      await sink.addStream(
        c.timeout(const Duration(seconds: 30)).map((b) {
          n += b.length;
          if (boyut > 0) ilerleme((n / boyut).clamp(0, 1).toDouble());
          return b;
        }),
      );
      await sink.close();
      sink = null;
      return await hedef.length() == boyut;
    } catch (e) {
      Gunluk.yaz('TAŞIMA indirilemedi HATA $e');
      try {
        await sink?.close();
      } catch (_) {}
      return false;
    }
  }

  /// Bağlı bilgisayarda çevrimdışı da çalışan şifre kontrolü.
  bool yerelSifreDogru(String sifre) =>
      Giris.ozet(sifre, _ayar['ag_sifre_tuz'] ?? '') == (_ayar['ag_sifre_ozet'] ?? '-');

  /// Son katılmada bir telefonun eşleşmesi kaldırıldı mı (kullanıcıya söylenir).
  bool telefonAyrildi = false;

  static const _katilirkenSilinen = [...AgSabit.esitlenen, 'emsal', 'ag_surum', 'ag_giden', 'ag_mesaj'];

  /// Test: yedek diske yazıldıktan sonra, doğrulanmadan önce çağrılır.
  @visibleForTesting
  Future<void> Function(File)? testYedekYazildi;

  static Future<Map<String, int>> _sayilar(DatabaseExecutor d) async => {
    for (final t in _katilirkenSilinen) t: Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM $t')) ?? 0,
  };

  /// Bu bağlantıda şimdiye kadar değişen satır sayısı; yedekten sonra yazılan bir şey olursa artar.
  static Future<int> _degisim(DatabaseExecutor d) async =>
      Sqflite.firstIntValue(await d.rawQuery('SELECT total_changes()')) ?? 0;

  /// Ofise katılınca yerel kayıtlar silinir; önce ayrı bir klasöre yedeklenir ve yedek geri açılıp doğrulanır.
  /// .compass dosyası geri yüklemek içindir; komisyon, anahtar, hedef gibi onda olmayan kayıtlar için veritabanının
  /// kopyası da saklanır. Yedeğin alındığı an döner; alınamadı ya da doğrulanamadıysa null.
  Future<int?> _katilmaYedegi() async {
    final s = _s!;
    Directory? klasor;
    File? gecici;
    YedekOnizleme? acilan;
    try {
      await TelEsitleyici.tablolariKur(_db);
      final an = await _degisim(_db);
      final sayi = await _sayilar(_db);
      if (sayi.values.every((n) => n == 0)) return an;
      klasor = await _klasor(p.join('katilmadan_once_yedek', '${DateTime.now().millisecondsSinceEpoch}'));
      gecici = (await Yedek.olustur(s)).dosya!;
      final dosya = await gecici.copy(p.join(klasor.path, p.basename(gecici.path)));
      final kopyaYol = p.join(klasor.path, 'kayitlar.db');
      await _db.execute('VACUUM INTO ?', [kopyaYol]);
      await testYedekYazildi?.call(dosya);

      acilan = await Yedek.ac(dosya);
      Future<int> ajanda(String ad) async =>
          (jsonDecode(await File(p.join(acilan!.kok.path, 'ajanda', ad)).readAsString()) as List).length;
      if (acilan.mulk != sayi['mulk'] ||
          acilan.musteri != sayi['musteri'] ||
          await ajanda('randevular.json') != sayi['randevu'] ||
          await ajanda('kiralar.json') != sayi['kira']) {
        throw const FormatException('yedek eksik');
      }
      final kopya = await openDatabase(kopyaYol, singleInstance: false);
      try {
        final saglam = (await kopya.rawQuery('PRAGMA integrity_check')).first.values.first == 'ok';
        if (!saglam || !mapEquals(await _sayilar(kopya), sayi)) throw const FormatException('kopya eksik');
        await kopya.delete('ayar'); // oturum ve şifre özetleri kopyada durmasın
        await kopya.execute('VACUUM');
      } finally {
        await kopya.close();
      }
      return an;
    } catch (_) {
      try {
        await klasor?.delete(recursive: true); // yarım yedek sağlam sanılmasın
      } catch (_) {}
      return null;
    } finally {
      await acilan?.temizle();
      try {
        if (gecici != null && await gecici.exists()) await gecici.delete();
      } catch (_) {}
    }
  }

  /// Yedekten sonra bir kayıt değiştiyse hiçbir şey silmeden false döner.
  Future<bool> _yerelVeriyiTemizle(int yedekAni) async {
    final silindi = await _db.transaction((t) async {
      if (await _degisim(t) != yedekAni) return false;
      telefonAyrildi = (await t.query('tel_durum', limit: 1)).isNotEmpty;
      // Telefon bu boşaltmayı "kullanıcı sildi" sanıp kendi kayıtlarını silmesin: eşitleme geçmişi aynı işlemde
      // silinir, anahtar değişince eşleşme kalkar.
      for (final tablo in [..._katilirkenSilinen, 'tel_durum', 'tel_kimlik']) {
        await t.delete(tablo);
      }
      await t.update('ayar', {'deger': TelEsitleyici.yeniUuid()}, where: 'anahtar = ?', whereArgs: ['tel_anahtar']);
      return true;
    });
    if (silindi) await _s!.load();
    return silindi;
  }

  // ---------------- Veritabanı kancası ----------------

  bool _esitlenir(String tablo) => AgSabit.esitlenen.contains(tablo);

  bool _sessiz = false;

  /// Telefondan gelen kayıtları yazarken soru sorulmaz (randevu çakışması gibi).
  Future<void> sessizce(Future<void> Function() yaz) async {
    _sessiz = true;
    try {
      await yaz();
    } finally {
      _sessiz = false;
    }
  }

  @override
  int? yeniId(String tablo) {
    if (!_esitlenir(tablo) || tablo == 'ag_sorumlu' || tablo == 'ag_komisyon' || tablo == 'ag_prim') return null;
    _sayac++;
    return _ofset + _sayac;
  }

  @override
  Future<void> once(String tablo, String islem, int? id, Map<String, Object?>? veri) async {
    if (!_esitlenir(tablo)) return;
    final g = Yetki.gerekli(tablo, islem);
    if (g != null && !yetkili(g)) throw YetkiYok(g);
    if (tablo == 'randevu' && veri != null && islem != 'sil' && !_sessiz) await _cakismaKontrol(id, veri);
    if (tablo == 'musteri' && veri != null && islem == 'ekle' && !_sessiz) await _musteriCakismasi(veri);
    if (ana && id != null) _eski['$tablo:$id'] = await depo?.satir(tablo, id);
  }

  @override
  Future<void> sonra(String tablo, String islem, int id) async {
    if (!_esitlenir(tablo)) return;
    await _yerelYazildi(tablo, id, islem);
  }

  Future<void> _cakismaKontrol(int? id, Map<String, Object?> veri) async {
    final mulk = veri['mulk_id'];
    final bas = DateTime.tryParse(veri['baslangic'] as String? ?? '');
    if (mulk is! int || bas == null) return;
    final bit = bas.add(Duration(minutes: (veri['sure_dk'] as int?) ?? 60));
    final s = _s!;
    for (final r in s.randevular) {
      if (r.id == id || r.mulkId != mulk) continue;
      if (r.baslangic.isBefore(bit) && r.bitis.isAfter(bas)) {
        final kim = ad(_olusturanlar['randevu:${r.id}'] ?? ben);
        final c = baglam?.call();
        if (c == null || !c.mounted) return;
        final devam = await showDialog<bool>(
          context: c,
          builder:
              (ctx) => AlertDialog(
                title: Text(L.t('ag.cakisma_baslik')),
                content: Text(
                  L.t('ag.cakisma_metin', {
                    'mulk': s.mulkById(mulk)?.baslik ?? '',
                    'saat':
                        '${r.baslangic.hour.toString().padLeft(2, '0')}:${r.baslangic.minute.toString().padLeft(2, '0')}',
                    'kim': kim,
                  }),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('ag.saati_degistir'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('ag.yine_kaydet'))),
                ],
              ),
        );
        if (devam != true) throw const IslemIptal();
        return;
      }
    }
  }

  Future<void> _yerelYazildi(String tablo, int id, String islem) async {
    final zaman = DateTime.now().millisecondsSinceEpoch;
    final veri = islem == 'sil' ? null : await _satir(tablo, id);
    if (ana) {
      final eski = _eski.remove('$tablo:$id');
      await depo!.kaydet(tablo, id, islem, eski, veri, zaman, ben);
      sunucu?.degisimVar();
    } else {
      final once = _olusturanlar['$tablo:$id'];
      final olusturan = (once == null || once.isEmpty) ? ben : once;
      await _db.insert('ag_surum', {
        'tablo': tablo,
        'id': id,
        'zaman': zaman,
        'kim': ben,
        'olusturan': olusturan,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _db.insert('ag_giden', {
        'tablo': tablo,
        'id': id,
        'islem': islem,
        'veri': veri == null ? null : jsonEncode(veri),
        'zaman': zaman,
      });
      bekleyen++;
      _itmeZamanla();
    }
    _olusturanlar.putIfAbsent('$tablo:$id', () => ben);
    if (tablo.startsWith('ag_')) await _yerelYenile();
    notifyListeners();
    if (ana && tablo == 'musteri' && islem == 'ekle') unawaited(dagit());
  }

  Future<Map<String, Object?>?> _satir(String tablo, int id) async {
    final r = await _db.query(tablo, where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : satirKopya(r.first);
  }

  String? olusturan(String tablo, int? id) => id == null ? null : _olusturanlar['$tablo:$id'];

  // ---------------- Bağlı bilgisayar: bağlantı ve eşitleme ----------------

  HttpClient? _http;
  String? _httpIz;

  /// Yalnızca sertifikası [iz] olan ana bilgisayarla konuşan istemci.
  HttpClient _istemci(String iz) {
    if (_http == null || _httpIz != iz) {
      _http?.close(force: true);
      _http = TelSertifika.istemci(iz)..connectionTimeout = const Duration(seconds: 3);
      _httpIz = iz;
    }
    return _http!;
  }

  Future<(int, Map<String, dynamic>)> _ham(
    String yontem,
    String adres,
    String yol, {
    Object? json,
    String? iz,
    Duration sure = const Duration(seconds: 8),
  }) async {
    final sw = Stopwatch()..start();
    try {
      final r = await _istemci(iz ?? _anaIz).openUrl(yontem, Uri.parse('https://$adres$yol')).timeout(sure);
      final token = _ayar['ag_token'];
      // Girişte (iz verilince) eski oturum başka bir ofise ait olabilir; gönderilmez.
      if (iz == null && token != null && token.isNotEmpty) r.headers.set('x-compass-token', token);
      if (json != null) {
        r.headers.contentType = ContentType.json;
        r.write(jsonEncode(json));
      }
      final c = await r.close().timeout(sure);
      final metin = await utf8.decoder.bind(c).join().timeout(sure);
      Gunluk.ag(yontem, 'ofis $adres$yol', sw, durum: c.statusCode);
      if (c.statusCode != 200 || metin.isEmpty) return (c.statusCode, <String, dynamic>{});
      return (200, Map<String, dynamic>.from(jsonDecode(metin) as Map));
    } catch (e) {
      Gunluk.ag(yontem, 'ofis $adres$yol', sw, hata: e);
      return (0, <String, dynamic>{});
    }
  }

  Future<(int, Map<String, dynamic>)> _istek(String yontem, String yol, {Object? json}) =>
      _ham(yontem, anaAdres, yol, json: json, sure: const Duration(seconds: 30));

  Future<void> _baglan() async {
    if (!bagliMod || bagli || _baglaniyor || (_ayar['ag_token'] ?? '').isEmpty) return;
    if (kodGerekli) {
      if (hata != 'oturum') _oturumDustu();
      return;
    }
    _baglaniyor = true;
    try {
      var d = await _ham('GET', anaAdres, '/durum', sure: const Duration(seconds: 2));
      if (d.$1 != 200 || d.$2['ofisId'] != _ayar['ag_ofis_id']) {
        final l = await agAra();
        final b = l.where((x) => x.ofisId == _ayar['ag_ofis_id']).firstOrNull;
        if (b == null) return;
        await _s!.setAyar('ag_ana_adres', b.adres);
        d = await _ham('GET', anaAdres, '/durum', sure: const Duration(seconds: 2));
        if (d.$1 != 200) return;
      }
      if ((d.$2['ad'] as String?)?.isNotEmpty == true) await _s!.setAyar('ag_ofis_ad', d.$2['ad'] as String);
      await _canliAc();
      if (_ws == null) return;
      bagli = true;
      hata = '';
      notifyListeners();
      await _benYenile();
      await _adlariYenile();
      await esitle();
      await _mesajlariCek();
      await _bekleyenMesajlar();
      await ortakYenile();
      await istekleriYenile();
    } finally {
      _baglaniyor = false;
    }
  }

  Future<void> _canliAc() async {
    try {
      final ws = await WebSocket.connect(
        'wss://$anaAdres/canli?token=${_ayar['ag_token']}',
        customClient: _istemci(_anaIz),
      ).timeout(const Duration(seconds: 4));
      ws.pingInterval = const Duration(seconds: 10);
      _ws = ws;
      ws.listen(_canliOlay, onDone: _koptu, onError: (_) => _koptu(), cancelOnError: true);
      ws.add(jsonEncode({'tip': 'durum', 'durum': _pencere}));
    } on WebSocketException catch (e) {
      if (e.message.contains('401')) _oturumDustu();
    } catch (_) {}
  }

  void _koptu() {
    _ws = null;
    if (!bagli) return;
    bagli = false;
    kisiler = [];
    kilitler = {};
    notifyListeners();
  }

  void _oturumDustu() {
    hata = 'oturum';
    notifyListeners();
  }

  /// Kayıtlı ofisin ana bilgisayarını ağda arar, adresi değiştiyse kaydeder.
  Future<void> adresiYenile() async {
    final b = (await agAra()).where((x) => x.ofisId == _ayar['ag_ofis_id']).firstOrNull;
    if (b != null) await _s!.setAyar('ag_ana_adres', b.adres);
  }

  /// Şifre değişti ya da oturum düştüyse yeniden giriş.
  /// [iz]: güvenlik kodu şimdi onaylandıysa; verilmezse kayıtlı kimlik kullanılır.
  Future<String?> yenidenGiris(String sifre, {String? iz}) async {
    final r = await baglan(anaAdres, ben, sifre, iz: iz ?? _anaIz);
    if (r == null) hata = '';
    notifyListeners();
    return r;
  }

  void _canliOlay(dynamic veri) {
    try {
      final j = jsonDecode(veri as String) as Map<String, dynamic>;
      switch (j['tip']) {
        case 'kisiler':
          kisiler =
              [
                for (final k in j['liste'] as List) AgKisi.fromJson(Map<String, dynamic>.from(k as Map)),
              ].where((k) => k.kullanici != ben).toList();
          for (final k in kisiler) {
            adlar[k.kullanici] = k.ad;
          }
          notifyListeners();
        case 'kilitler':
          kilitler = {
            for (final k in j['liste'] as List)
              k['anahtar'] as String: (kim: k['kim'] as String, ad: k['ad'] as String),
          };
          notifyListeners();
        case 'degisim':
          unawaited(esitle());
        case 'mesaj':
        case 'okundu':
          final m = AgMesaj.fromJson(Map<String, dynamic>.from(j['mesaj'] as Map));
          unawaited(_mesajKaydet(m).then((_) => _mesajGeldi(m)));
        case 'yetki':
          unawaited(_benYenile().then((_) => _adlariYenile()));
        case 'ortak':
          unawaited(ortakYenile());
        case 'istek':
          unawaited(istekleriYenile());
        case 'yedek':
          _uzakYedekHata = j['hata'] as String?;
          notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _benYenile() async {
    final c = await _istek('GET', '/ben');
    if (c.$1 == 401) return _oturumDustu();
    if (c.$1 != 200) return;
    // Görebildiği kayıtlar değiştiyse (yalnızca kendi müşterileri, prim oranları) ofis baştan alınır:
    // artık görmemesi gerekenler bu bilgisayarda kalmaz, yeni gördükleri gelir.
    String gorunen() => '$yonetici|${yetkiler[Yetki.sadeceKendi] == true}|${yetkili(Yetki.komisyon)}';
    final once = gorunen();
    await _s!.setAyar('ag_rol', c.$2['rol'] as String? ?? 'danisman');
    await _s!.setAyar('ag_yetkiler', jsonEncode(c.$2['yetkiler'] ?? {}));
    await _s!.setAyar('ag_ad', c.$2['ad'] as String? ?? '');
    notifyListeners();
    if (gorunen() != once) {
      await _s!.setAyar('ag_tam', '0');
      await esitle();
    }
  }

  void _itmeZamanla() {
    if (!bagliMod) return;
    _itme?.cancel();
    _itme = Timer(const Duration(milliseconds: 400), () => esitle());
  }

  /// Bekleyen değişiklikleri gönderir, yenilerini alır.
  Future<void> esitle() async {
    if (!bagliMod || !bagli) return;
    if (_esitleniyor) {
      _tekrar = true;
      return;
    }
    _esitleniyor = true;
    try {
      do {
        _tekrar = false;
        await _esitleBirKez();
      } while (_tekrar && bagli);
    } finally {
      _esitleniyor = false;
    }
  }

  Future<void> _esitleBirKez() async {
    final gidenler = await _db.query('ag_giden', orderBy: 'seq', limit: 300);
    final sonSeq = int.tryParse(_ayar['ag_son_seq'] ?? '') ?? 0;
    final tamGerek = _ayar['ag_tam'] != '1';
    final c = await _istek(
      'POST',
      '/esitle',
      json: {
        'sonSeq': sonSeq,
        'tam': tamGerek,
        'gidenler': [
          for (final g in gidenler)
            {
              'seq': g['seq'],
              'tablo': g['tablo'],
              'id': g['id'],
              'islem': g['islem'],
              'veri': g['veri'] == null ? null : jsonDecode(g['veri'] as String),
              'zaman': g['zaman'],
            },
        ],
      },
    );
    if (c.$1 == 401) return _oturumDustu();
    if (c.$1 != 200) return;
    final j = c.$2;
    final kabul = [for (final k in j['kabul'] as List? ?? const []) (k as num).toInt()];
    if (kabul.isNotEmpty) {
      await _db.delete('ag_giden', where: 'seq IN (${List.filled(kabul.length, '?').join(',')})', whereArgs: kabul);
    }
    final medya = <String>{};
    for (final r in j['red'] as List? ?? const []) {
      medya.addAll(await _uygula(AgDegisim.fromJson(Map<String, dynamic>.from(r as Map))));
    }
    for (final ad in (j['eksikMedya'] as List? ?? const []).cast<String>()) {
      final f = File(p.join((await FotoDeposu.klasor()).path, ad));
      if (await f.exists()) {
        await _yukle('/medya/${Uri.encodeComponent(ad)}', f);
      }
    }
    if (j['tam'] != null) {
      // İstemediğimiz hâlde ofis baştan geldiyse ana bilgisayarda eski bir yedek yüklenmiştir.
      if (!tamGerek) await _ofisDegisimKopyasi();
      medya.addAll(await _tamUygula(Map<String, dynamic>.from(j['tam'] as Map)));
    } else {
      var son = sonSeq;
      for (final d in j['degisimler'] as List? ?? const []) {
        final x = AgDegisim.fromJson(Map<String, dynamic>.from(d as Map));
        final bekleyenVar =
            (await _db.query(
              'ag_giden',
              where: 'tablo = ? AND id = ?',
              whereArgs: [x.tablo, x.id],
              limit: 1,
            )).isNotEmpty;
        if (!bekleyenVar) medya.addAll(await _uygula(x));
        if (x.seq > son) son = x.seq;
      }
      final sunucuSon = (j['sonSeq'] as num?)?.toInt() ?? son;
      await _s!.setAyar('ag_son_seq', '${sunucuSon > son ? sunucuSon : son}');
    }
    await _medyaIndir(medya);
    bekleyen = await _bekleyenSay();
    await _s!.load();
    await _yerelYenile();
    notifyListeners();
    if (gidenler.length >= 300) _tekrar = true;
  }

  /// Buradaki kayıtlar ana bilgisayardakinden yeni olabilir: üzerine yazılmadan önce kopyaları saklanır.
  Future<void> _ofisDegisimKopyasi() async {
    try {
      final d = await _klasor(p.join('yedekten_once', '${DateTime.now().millisecondsSinceEpoch}'));
      final yol = p.join(d.path, 'kayitlar.db');
      await _db.execute('VACUUM INTO ?', [yol]);
      final k = await openDatabase(yol, singleInstance: false);
      await k.delete('ayar'); // oturum ve şifre özetleri kopyada durmasın
      await k.close();
      Gunluk.yaz('OFİS baştan alınıyor, önceki kayıtlar saklandı');
    } catch (e) {
      Gunluk.yaz('OFİS baştan alınıyor, önceki kayıtlar saklanamadı HATA $e');
    }
  }

  /// Gelen değişikliği bu bilgisayara yazar; indirilmesi gereken medya adlarını döner.
  Future<List<String>> _uygula(AgDegisim d) async {
    if (!_esitlenir(d.tablo)) return const [];
    if (d.islem == 'sil' || d.veri == null) {
      await _db.delete(d.tablo, where: 'id = ?', whereArgs: [d.id]);
    } else {
      await _db.insert(d.tablo, {...d.veri!, 'id': d.id}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await _db.insert('ag_surum', {
      'tablo': d.tablo,
      'id': d.id,
      'zaman': d.zaman,
      'kim': d.kim,
      'olusturan': d.olusturan,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (d.tablo == 'mulk' && d.veri != null) {
      return [
        for (final a in ['fotolar', 'videolar']) ...AgDepo.medyaAdlari(d.veri![a]),
      ];
    }
    return const [];
  }

  Future<List<String>> _tamUygula(Map<String, dynamic> tam) async {
    final medya = <String>[];
    final tablolar = Map<String, dynamic>.from(tam['tablolar'] as Map);
    await _db.transaction((t) async {
      for (final tablo in AgSabit.esitlenen) {
        await t.delete(tablo);
        for (final r in (tablolar[tablo] as List? ?? const [])) {
          final satir = Map<String, Object?>.from(r as Map);
          await t.insert(tablo, satir, conflictAlgorithm: ConflictAlgorithm.replace);
          if (tablo == 'mulk') {
            for (final a in ['fotolar', 'videolar']) {
              medya.addAll(AgDepo.medyaAdlari(satir[a]));
            }
          }
        }
      }
      await t.delete('ag_surum');
      for (final r in (tam['surumler'] as List? ?? const [])) {
        await t.insert('ag_surum', Map<String, Object?>.from(r as Map), conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await _s!.setAyar('ag_son_seq', '${(tam['sonSeq'] as num?)?.toInt() ?? 0}');
    await _s!.setAyar('ag_tam', '1');
    return medya;
  }

  Future<void> _medyaIndir(Iterable<String> adlar) async {
    final klasor = (await FotoDeposu.klasor()).path;
    for (final ad in adlar.toSet()) {
      final f = File(p.join(klasor, ad));
      if (await f.exists()) continue;
      await _indir('/medya/${Uri.encodeComponent(ad)}', f);
    }
  }

  Future<bool> _indir(String yol, File hedef) async {
    try {
      final r = await _istemci(_anaIz).getUrl(Uri.parse('https://$anaAdres$yol'));
      r.headers.set('x-compass-token', _ayar['ag_token'] ?? '');
      final c = await r.close();
      if (c.statusCode != 200) {
        await c.drain<void>();
        return false;
      }
      await hedef.parent.create(recursive: true);
      final gecici = File('${hedef.path}.indiriliyor');
      final sink = gecici.openWrite();
      await sink.addStream(c);
      await sink.close();
      await gecici.rename(hedef.path);
      Gunluk.yaz('AĞ ofis dosya indirildi $yol');
      FotoDeposu.geldi();
      return true;
    } catch (e) {
      Gunluk.yaz('AĞ ofis dosya indirilemedi $yol HATA $e');
      return false;
    }
  }

  Future<String?> _yukle(String yol, File f) async {
    try {
      final r = await _istemci(_anaIz).openUrl('PUT', Uri.parse('https://$anaAdres$yol'));
      r.headers.set('x-compass-token', _ayar['ag_token'] ?? '');
      r.contentLength = await f.length();
      await r.addStream(f.openRead());
      final c = await r.close();
      final metin = await utf8.decoder.bind(c).join();
      Gunluk.yaz('AĞ ofis dosya gönderildi $yol → ${c.statusCode}');
      if (c.statusCode != 200) return null;
      return (jsonDecode(metin) as Map)['anahtar'] as String? ?? '';
    } catch (e) {
      Gunluk.yaz('AĞ ofis dosya gönderilemedi $yol HATA $e');
      return null;
    }
  }

  // ---------------- Pencere ve güç durumu ----------------

  /// cevrimici | tepside | uyku | cikti | kapandi
  void pencereDurumu(String durum) {
    _pencere = durum;
    if (ana) {
      sunucu?.anaDurumu(durum == 'cevrimici' ? 'cevrimici' : durum);
    } else {
      try {
        _ws?.add(jsonEncode({'tip': 'durum', 'durum': durum}));
      } catch (_) {}
    }
    if (durum == 'uyandi') {
      _pencere = 'cevrimici';
      unawaited(_baglan());
    }
  }

  // ---------------- Mesajlar ----------------

  Future<void> _mesajKaydet(AgMesaj m) async {
    if (ana) return;
    await _db.delete('ag_mesaj', where: 'uuid = ?', whereArgs: [m.uuid]);
    await _db.insert('ag_mesaj', m.satir(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  void _mesajGeldi(AgMesaj m) {
    final i = mesajlar.indexWhere((x) => x.uuid == m.uuid);
    final yeni = i < 0;
    if (yeni) {
      mesajlar.add(m);
    } else {
      mesajlar[i] = m;
    }
    if (yeni && m.kimden != ben && (m.ekler.isNotEmpty || m.tur == 'atama' || m.tur == 'talimat')) {
      zarf.value = m;
    }
    notifyListeners();
  }

  Future<void> _mesajlariCek() async {
    final r = await _db.rawQuery('SELECT MAX(seq) AS s FROM ag_mesaj WHERE seq > 0');
    final c = await _istek('GET', '/mesajlar?sonra=${(r.first['s'] as int?) ?? 0}');
    if (c.$1 != 200) return;
    for (final x in c.$2['liste'] as List) {
      await _mesajKaydet(AgMesaj.fromJson(Map<String, dynamic>.from(x as Map)));
    }
    await _yerelYenile();
    notifyListeners();
  }

  /// Mesaj gönderir; dosyalar: (yol, tablo, kayıt, bölüm).
  Future<void> mesajGonder(
    String kime,
    String tur,
    String metin, {
    List<({String yol, String tablo, int kayit, String bolum})> dosyalar = const [],
  }) async {
    final m = AgMesaj(
      uuid: yeniUuid(),
      kimden: ben,
      kime: kime,
      tur: tur,
      metin: metin,
      zaman: DateTime.now(),
      seq: -DateTime.now().microsecondsSinceEpoch,
      ekler: [
        for (final d in dosyalar)
          AgEk(
            anahtar: 'yerel:${d.yol}',
            ad: p.basename(d.yol),
            boyut: File(d.yol).existsSync() ? File(d.yol).lengthSync() : 0,
            tablo: d.tablo,
            kayit: d.kayit,
            bolum: d.bolum,
          ),
      ],
      bekliyor: true,
    );
    if (ana) {
      final g = await _mesajiAnaGonder(m);
      _mesajGeldi(g);
      return;
    }
    await _db.insert('ag_mesaj', m.satir());
    mesajlar.add(m);
    notifyListeners();
    await _bekleyenMesajlar();
  }

  Future<AgMesaj> _mesajiAnaGonder(AgMesaj m) async {
    final ekler = <AgEk>[];
    for (final e in m.ekler) {
      if (e.anahtar.startsWith('yerel:')) {
        final f = File(e.anahtar.substring(6));
        final anahtar = await depo!.dosyaKaydet(f.openRead(), e.ad, ben);
        ekler.add(AgEk(anahtar: anahtar, ad: e.ad, boyut: e.boyut, tablo: e.tablo, kayit: e.kayit, bolum: e.bolum));
      } else {
        ekler.add(e);
      }
    }
    final g = await depo!.mesajEkle(
      AgMesaj(uuid: m.uuid, kimden: m.kimden, kime: m.kime, tur: m.tur, metin: m.metin, zaman: m.zaman, ekler: ekler),
    );
    sunucu?.mesajYayini(g);
    return g;
  }

  Future<void> _bekleyenMesajlar() async {
    if (!bagli) return;
    for (final r in await _db.query('ag_mesaj', where: 'bekliyor = 1', orderBy: 'zaman')) {
      final m = AgMesaj.satirdan(r);
      final ekler = <AgEk>[];
      var tamam = true;
      for (final e in m.ekler) {
        if (e.anahtar.startsWith('yerel:')) {
          final f = File(e.anahtar.substring(6));
          final anahtar = await f.exists() ? await _yukle('/dosya?ad=${Uri.encodeQueryComponent(e.ad)}', f) : '';
          if (anahtar == null) {
            tamam = false;
            break;
          }
          if (anahtar.isEmpty) continue;
          ekler.add(AgEk(anahtar: anahtar, ad: e.ad, boyut: e.boyut, tablo: e.tablo, kayit: e.kayit, bolum: e.bolum));
        } else {
          ekler.add(e);
        }
      }
      if (!tamam) return;
      final gonder = AgMesaj(
        uuid: m.uuid,
        kimden: m.kimden,
        kime: m.kime,
        tur: m.tur,
        metin: m.metin,
        zaman: m.zaman,
        ekler: ekler,
      );
      final c = await _istek('POST', '/mesaj', json: gonder.toJson());
      if (c.$1 != 200) return;
      final g = AgMesaj.fromJson(c.$2);
      await _db.delete('ag_mesaj', where: 'uuid = ?', whereArgs: [m.uuid]);
      await _mesajKaydet(g);
      _mesajGeldi(g);
    }
  }

  Future<void> okundu(String konusma) async {
    final l = [
      for (final m in mesajlar)
        if (m.konusma(ben) == konusma && m.seq > 0 && m.kimden != ben && !m.okuyanlar.contains(ben)) m,
    ];
    if (l.isEmpty) return;
    for (final m in l) {
      m.okuyanlar.add(ben);
      await _mesajKaydet(m);
    }
    notifyListeners();
    final seqler = [for (final m in l) m.seq];
    if (ana) {
      for (final m in await depo!.okundu(seqler, ben)) {
        sunucu?.mesajYayini(m, yeni: false);
      }
    } else if (bagli) {
      await _istek('POST', '/okundu', json: {'seqler': seqler});
    }
  }

  /// Ekin bu bilgisayardaki kopyası (yoksa ana bilgisayardan indirilir).
  Future<File?> ekDosyasi(AgEk e) async {
    if (e.anahtar.startsWith('yerel:')) return File(e.anahtar.substring(6));
    final klasor = await _klasor('indirilen');
    final f = File(p.join(klasor.path, '${e.anahtar}_${AgDepo.guvenliAd(e.ad)}'));
    if (await f.exists()) return f;
    if (ana) {
      final k = depo!.dosya(e.anahtar);
      if (k == null || !await k.exists()) return null;
      return k.copy(f.path);
    }
    if (!bagli) return null;
    return await _indir('/dosya/${e.anahtar}', f) ? f : null;
  }

  static const _resimler = ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.bmp', '.gif'];

  /// Zarftaki "İndir": her dosya gönderenin seçtiği yere, gönderen ve zamanla kaydedilir.
  /// Kaydedilen yerlerin adlarını döner.
  Future<List<String>> ekleriKaydet(AgMesaj m) async {
    final s = _s!;
    final yerler = <String>[];
    for (final e in m.ekler) {
      final f = await ekDosyasi(e);
      if (f == null) continue;
      final mulk = e.tablo == 'mulk' ? s.mulkById(e.kayit) : null;
      final musteri = e.tablo == 'musteri' ? s.musteriById(e.kayit) : null;
      if (mulk != null && e.bolum == 'foto' && _resimler.contains(p.extension(e.ad).toLowerCase())) {
        final ad = '${DateTime.now().microsecondsSinceEpoch}${p.extension(e.ad).toLowerCase()}';
        await f.copy(p.join((await FotoDeposu.klasor()).path, ad));
        final y = Mulk.fromMap(mulk.toMap())..fotolar = [...mulk.fotolar, MedyaKaydi(ad, 'genel')];
        await s.saveMulk(y);
        yerler.add('${mulk.baslik} › ${L.t('ag.fotograflar')}');
      } else if (mulk != null || musteri != null) {
        await belgeKaydi(e.tablo, e.kayit, e.ad, e.anahtar, e.boyut, m.kimden, m.zaman);
        yerler.add('${mulk?.baslik ?? musteri!.ad} › ${L.t('ag.dosyalar')}');
      } else {
        await _db.insert('ag_gelen', {
          'ad': e.ad,
          'yol': f.path,
          'gonderen': m.kimden,
          'zaman': m.zaman.millisecondsSinceEpoch,
        });
        yerler.add(L.t('ag.gelenler'));
      }
    }
    if (zarf.value?.uuid == m.uuid) zarf.value = null;
    await okundu(m.konusma(ben));
    notifyListeners();
    return yerler;
  }

  Future<List<Map<String, Object?>>> gelenler() async => [
    for (final r in await _db.query('ag_gelen', orderBy: 'zaman DESC')) satirKopya(r),
  ];

  // ---------------- Kayda bağlı dosyalar ----------------

  Future<void> belgeKaydi(
    String tablo,
    int kayit,
    String ad,
    String anahtar,
    int boyut,
    String gonderen,
    DateTime zaman,
  ) async {
    final id = yeniId('ag_belge')!;
    await _db.insert('ag_belge', {
      'id': id,
      'tablo': tablo,
      'kayit': kayit,
      'ad': ad,
      'anahtar': anahtar,
      'boyut': boyut,
      'gonderen': gonderen,
      'zaman': zaman.millisecondsSinceEpoch,
    });
    await _yerelYazildi('ag_belge', id, 'ekle');
  }

  Future<List<Map<String, Object?>>> belgeler(String tablo, int kayit) async => [
    for (final r in await _db.query(
      'ag_belge',
      where: 'tablo = ? AND kayit = ?',
      whereArgs: [tablo, kayit],
      orderBy: 'zaman DESC',
    ))
      satirKopya(r),
  ];

  /// Bilgisayardan dosyayı kayda ekler (ana bilgisayara yüklenir). Hata anahtarı ya da null.
  Future<String?> belgeEkle(String tablo, int kayit, File f) async {
    final ad = p.basename(f.path);
    String? anahtar;
    if (ana) {
      anahtar = await depo!.dosyaKaydet(f.openRead(), ad, ben);
    } else if (bagli) {
      anahtar = await _yukle('/dosya?ad=${Uri.encodeQueryComponent(ad)}', f);
    }
    if (anahtar == null || anahtar.isEmpty) return 'cevrimdisi';
    await belgeKaydi(tablo, kayit, ad, anahtar, await f.length(), ben, DateTime.now());
    return null;
  }

  Future<void> belgeSil(int id) async {
    await _db.delete('ag_belge', where: 'id = ?', whereArgs: [id]);
    await _yerelYazildi('ag_belge', id, 'sil');
  }

  // ---------------- Sorumlu (iş atama) ----------------

  String? sorumlu(String tablo, int? kayit) {
    if (kayit == null) return null;
    final k = _sorumlular['$tablo:$kayit'];
    return k == null || k.isEmpty ? null : k;
  }

  Future<void> sorumluAta(String tablo, int kayit, String kullanici, {required String kayitAdi}) async {
    if (!yonetici) throw const YetkiYok('atama');
    final id = sorumluNo(tablo, kayit);
    if (kullanici.isEmpty) {
      await _db.delete('ag_sorumlu', where: 'id = ?', whereArgs: [id]);
      await _yerelYazildi('ag_sorumlu', id, 'sil');
      return;
    }
    await _db.insert('ag_sorumlu', {
      'id': id,
      'tablo': tablo,
      'kayit': kayit,
      'kullanici': kullanici,
      'atayan': ben,
      'zaman': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _yerelYazildi('ag_sorumlu', id, 'guncelle');
    if (kullanici != ben) {
      await mesajGonder(kullanici, 'atama', L.t('ag.atama_metni', {'ad': kayitAdi, 'kim': benAd}));
    }
  }

  // ---------------- Geçmiş ----------------

  Future<List<AgOlay>?> gecmis(String tablo, int kayit) async {
    if (ana) return depo!.gecmis(tablo, kayit);
    if (!bagli) return null;
    final c = await _istek('GET', '/gecmis?tablo=$tablo&id=$kayit');
    if (c.$1 != 200) return null;
    return [for (final x in c.$2['liste'] as List) AgOlay.fromJson(Map<String, dynamic>.from(x as Map))];
  }

  Future<List<AgOlay>?> gunluk(DateTime gun) async {
    if (ana) return depo!.gunluk(gun);
    if (!bagli || !yonetici) return null;
    final g = '${gun.year}-${gun.month.toString().padLeft(2, '0')}-${gun.day.toString().padLeft(2, '0')}';
    final c = await _istek('GET', '/gunluk?gun=$g');
    if (c.$1 != 200) return null;
    return [for (final x in c.$2['liste'] as List) AgOlay.fromJson(Map<String, dynamic>.from(x as Map))];
  }

  // ---------------- Kayıt kilidi ----------------

  String _kilitAnahtari(String tablo, int id) => '$tablo:$id';

  /// Başkası düzenliyorsa onun adı; değilse kilidi alır ve null döner.
  Future<String?> kilitAl(String tablo, int id) async {
    final a = _kilitAnahtari(tablo, id);
    if (ana) {
      final k = sunucu?.kilit(a, ben, benAd, true);
      return k == null || k.tamam ? null : k.ad;
    }
    if (!bagli) return null;
    final c = await _istek('POST', '/kilit', json: {'anahtar': a, 'al': true});
    if (c.$1 != 200 || c.$2['tamam'] == true) return null;
    return c.$2['ad'] as String? ?? '';
  }

  Future<void> kilitBirak(String tablo, int id) async {
    final a = _kilitAnahtari(tablo, id);
    if (ana) {
      sunucu?.kilit(a, ben, benAd, false);
    } else if (bagli) {
      await _istek('POST', '/kilit', json: {'anahtar': a, 'al': false});
    }
  }

  /// Bu kaydı şu an başka biri düzenliyorsa onun adı.
  String? kilitSahibi(String tablo, int? id) {
    if (id == null) return null;
    final k = kilitler[_kilitAnahtari(tablo, id)];
    return k == null || k.kim == ben ? null : k.ad;
  }

  // ---------------- Ortak klasör ----------------

  Future<void> ortakYenile() async {
    if (ana) {
      ortak = await depo!.ortakDosyalar();
    } else if (bagli) {
      final c = await _istek('GET', '/ortak');
      if (c.$1 == 200) ortak = [for (final x in c.$2['liste'] as List) Map<String, Object?>.from(x as Map)];
    }
    notifyListeners();
  }

  Future<String?> ortakEkle(File f) async {
    final ad = p.basename(f.path);
    if (ana) {
      await depo!.dosyaKaydet(f.openRead(), ad, ben, ortak: true);
      sunucu?.yayin({'tip': 'ortak'});
    } else if (bagli) {
      final a = await _yukle('/dosya?ad=${Uri.encodeQueryComponent(ad)}&ortak=1', f);
      if (a == null) return 'cevrimdisi';
    } else {
      return 'cevrimdisi';
    }
    await ortakYenile();
    return null;
  }

  // ---------------- Kullanıcılar (ana bilgisayardaki yönetici) ----------------

  Future<List<Map<String, Object?>>> kullanicilar() async => ana ? depo!.kullanicilar() : const [];

  Future<String?> kullaniciEkle(String kullanici, String ad, String sifre, String rol) async {
    final r = await depo!.kullaniciEkle(kullanici, ad, sifre, rol);
    await _adlariYenile();
    sunucu?.yetkiDegisti();
    await sunucu?.kisiler();
    notifyListeners();
    return r;
  }

  Future<void> kullaniciGuncelle(String kullanici, {String? rol, Map<String, bool>? yetkiler}) async {
    await depo!.kullaniciGuncelle(kullanici, rol: rol, yetkiler: yetkiler);
    sunucu?.yetkiDegisti();
    notifyListeners();
  }

  Future<void> sifreSifirla(String kullanici, String sifre) async {
    await depo!.sifreSifirla(kullanici, sifre);
    notifyListeners();
  }

  Future<void> kullaniciSil(String kullanici) async {
    await depo!.kullaniciSil(kullanici);
    await _adlariYenile();
    sunucu?.yetkiDegisti();
    notifyListeners();
  }

  /// Bu bilgisayarın ağdaki IPv4 adresleri (yönetici bağlanacak kişilere söyler).
  Future<List<String>> yerelAdresler() async {
    try {
      final l = await NetworkInterface.list(type: InternetAddressType.IPv4);
      return [
        for (final i in l)
          for (final a in i.addresses)
            if (!a.isLoopback) a.address,
      ];
    } catch (_) {
      return const [];
    }
  }

  // ---------------- Kalabalık ofis ----------------

  /// Müşteri sayfasından "mesaj at" denince Mesajlar'ı o kişiyle açar (masaüstü kabuğu kurar).
  void Function(String kullanici)? mesajAc;

  static String telefonAnahtari(String t) {
    final r = t.replaceAll(RegExp(r'[^0-9]'), '');
    return r.length > 10 ? r.substring(r.length - 10) : r;
  }

  /// Aynı telefon numaralı müşteri ofiste varsa sorar; vazgeçilirse kayıt yapılmaz.
  Future<void> _musteriCakismasi(Map<String, Object?> veri) async {
    final tel = telefonAnahtari((veri['telefon'] as String?) ?? '');
    if (tel.length < 7) return;
    final s = _s!;
    final var_ = s.musteriler.where((m) => telefonAnahtari(m.telefon) == tel).firstOrNull;
    if (var_ == null) return;
    final kimin = sorumlu('musteri', var_.id) ?? olusturan('musteri', var_.id) ?? ben;
    final c = baglam?.call();
    if (c == null || !c.mounted) return;
    final gun = DateTime.now().difference(var_.olusturma).inDays;
    final secim = await showDialog<String>(
      context: c,
      builder:
          (ctx) => AlertDialog(
            title: Text(kimin == ben ? L.t('ofis.cakisma_sende') : L.t('ofis.cakisma_baslik', {'ad': ad(kimin)})),
            content: Text(L.t('ofis.cakisma_metin', {'musteri': var_.ad, 'gun': gun})),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, 'vazgec'), child: Text(L.t('ofis.vazgec'))),
              if (kimin != ben)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'mesaj'),
                  child: Text(L.t('ofis.mesaj_at', {'ad': ad(kimin).split(' ').first})),
                ),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'kaydet'), child: Text(L.t('ofis.yine_kaydet'))),
            ],
          ),
    );
    if (secim == 'kaydet') return;
    if (secim == 'mesaj') mesajAc?.call(kimin);
    throw const IslemIptal();
  }

  bool get dagitimAcik => _ayar['ag_dagit'] == '1';

  Future<void> dagitimAyarla(bool acik) async {
    final s = _s!;
    await s.setAyar('ag_dagit', acik ? '1' : '0');
    if (acik) await s.setAyar('ag_dagit_bas', DateTime.now().toIso8601String());
    notifyListeners();
  }

  /// Sıradaki danışmanlar (ada göre); dağıtım bu sırayla döner.
  Future<List<Map<String, Object?>>> danismanlar() async => [
    for (final r in await kullanicilar())
      if (r['rol'] == 'danisman') r,
  ];

  bool _dagitiyor = false;

  /// Ana bilgisayarda: sorumlusu olmayan yeni müşterileri atar. Danışman kendi eklediyse kendisine,
  /// yönetici ya da asistan eklediyse sıradaki danışmana.
  Future<void> dagit() async {
    if (!ana || !dagitimAcik || _dagitiyor) return;
    final bas = DateTime.tryParse(_ayar['ag_dagit_bas'] ?? '');
    if (bas == null) return;
    _dagitiyor = true;
    try {
      final liste = await danismanlar();
      if (liste.isEmpty) return;
      final adlar = [for (final r in liste) r['kullanici'] as String];
      // Liste henüz yenilenmemiş olabilir; doğrudan veritabanından okunur.
      for (final r in await _db.query('musteri', columns: ['id', 'ad', 'olusturma'])) {
        final id = r['id'] as int;
        final zaman = DateTime.tryParse((r['olusturma'] as String?) ?? '');
        if (zaman == null || !zaman.isAfter(bas) || sorumlu('musteri', id) != null) continue;
        final ekleyen = olusturan('musteri', id) ?? ben;
        String kime;
        if (adlar.contains(ekleyen)) {
          kime = ekleyen;
        } else {
          final son = adlar.indexOf(_ayar['ag_dagit_son'] ?? '');
          kime = adlar[(son + 1) % adlar.length];
          await _s!.setAyar('ag_dagit_son', kime);
        }
        await sorumluAta('musteri', id, kime, kayitAdi: (r['ad'] as String?) ?? '');
      }
    } catch (_) {
    } finally {
      _dagitiyor = false;
    }
  }

  Future<void> _ozelYaz(String tablo, Map<String, Object?> satir) async {
    await _db.insert(tablo, satir, conflictAlgorithm: ConflictAlgorithm.replace);
    await _yerelYazildi(tablo, satir['id'] as int, 'guncelle');
  }

  Future<void> komisyonKaydet(int mulk, String getiren, String satan, double getirenPay, double satanPay) async {
    if (!yetkili(Yetki.komisyon)) throw const YetkiYok(Yetki.komisyon);
    await _ozelYaz('ag_komisyon', {
      'id': mulk,
      'getiren': getiren,
      'satan': satan,
      'getiren_pay': getirenPay,
      'satan_pay': satanPay,
    });
  }

  /// Müşterinin her türden (arama, adres) bir yeri olur; yeniden atanınca taşınır.
  Future<void> konumKaydet(int musteri, String tur, double enlem, double boylam, String yer) async {
    if (!yetkili(Yetki.musteriDuzenle)) throw const YetkiYok(Yetki.musteriDuzenle);
    int? id;
    for (final k in musteriKonumlari) {
      if (k.musteri == musteri && k.tur == tur) id = k.id;
    }
    final v = {'musteri_id': musteri, 'tur': tur, 'enlem': enlem, 'boylam': boylam, 'yer': yer};
    if (ofis) return _ozelYaz('ag_musteri_konum', {'id': id ?? yeniIdOzel(), ...v});
    // Tek bilgisayarda ofis numaraları ve gönderilecekler sırası kullanılmaz.
    await _db.insert('ag_musteri_konum', {if (id != null) 'id': id, ...v}, conflictAlgorithm: ConflictAlgorithm.replace);
    await _konumYenile();
    notifyListeners();
  }

  Future<void> konumSil(int id) async {
    if (!yetkili(Yetki.musteriDuzenle)) throw const YetkiYok(Yetki.musteriDuzenle);
    await _db.delete('ag_musteri_konum', where: 'id = ?', whereArgs: [id]);
    if (ofis) return _yerelYazildi('ag_musteri_konum', id, 'sil');
    await _konumYenile();
    notifyListeners();
  }

  Future<void> primKaydet(int mulk, Prim p) async {
    if (!yetkili(Yetki.komisyon)) throw const YetkiYok(Yetki.komisyon);
    await _ozelYaz('ag_prim', p.satir(mulk));
  }

  Future<void> primOraniKaydet(String kullanici, PrimOrani o) async {
    if (!yonetici) throw const YetkiYok('prim');
    await _ozelYaz('ag_prim_oran', {
      'id': primOranlari[kullanici]?.id ?? yeniIdOzel(),
      'kullanici': kullanici,
      'oran': o.oran,
      'binde': o.binde ? 1 : 0,
    });
  }

  /// Kapanışı yapmış sayılan danışmanlar: prim kaydındaki iki taraf, eski kayıtta "satan", yoksa işin sahibi.
  Set<String> satisYapan(Mulk m) {
    final p = primler[m.id];
    if (p != null) {
      final k = {p.alici, p.satici}..remove('');
      if (k.isNotEmpty) return k;
    }
    final e = komisyonlar[m.id];
    return {e != null && e.satan.isNotEmpty ? e.satan : kimin('mulk', m.id)};
  }

  /// Kişinin bu işteki toplam primi. [tutar]: anlaşılan toplam hizmet bedeli.
  double primi(String kullanici, Mulk m, double tutar) {
    final p = primler[m.id];
    if (p != null) {
      final s = p.hesapla(m.kapanisFiyat ?? 0, kira: kiralama(m), tutar: tutar);
      return (p.alici == kullanici ? s.aliciPrim : 0) + (p.satici == kullanici ? s.saticiPrim : 0);
    }
    final e = komisyonlar[m.id];
    if (e == null) return 0;
    return tutar * ((e.getiren == kullanici ? e.getirenPay : 0) + (e.satan == kullanici ? e.satanPay : 0)) / 100;
  }

  static bool kiralama(Mulk m) => m.durum == 'kiralandi' || m.islem == 'kiralik';

  /// Anahtar kimde: son hareket "aldı" ise o kişide, değilse ofiste.
  ({String kim, DateTime zaman})? anahtarKimde(int? mulk) {
    final l = anahtarlar[mulk];
    if (l == null || l.isEmpty || l.first.islem != 'aldi') return null;
    return (kim: l.first.kim, zaman: l.first.zaman);
  }

  Future<void> anahtarIslem(int mulk, String islem) async {
    final id = yeniIdOzel();
    await _ozelYaz('ag_anahtar', {
      'id': id,
      'mulk_id': mulk,
      'kim': ben,
      'islem': islem,
      'zaman': DateTime.now().millisecondsSinceEpoch,
    });
  }

  int yeniIdOzel() {
    _sayac++;
    return _ofset + _sayac;
  }

  static String ayAnahtari(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  ({int portfoy, int satis})? hedef(String kullanici, DateTime ay) {
    final h = hedefler['$kullanici|${ayAnahtari(ay)}'];
    return h == null ? null : (portfoy: h.portfoy, satis: h.satis);
  }

  Future<void> hedefKaydet(String kullanici, DateTime ay, int portfoy, int satis) async {
    if (!yonetici) throw const YetkiYok('hedef');
    final a = ayAnahtari(ay);
    final id = hedefler['$kullanici|$a']?.id ?? yeniIdOzel();
    await _ozelYaz('ag_hedef', {'id': id, 'kullanici': kullanici, 'ay': a, 'portfoy': portfoy, 'satis': satis});
  }

  /// Kaydın kimin işi olduğu: sorumlu, yoksa ekleyen.
  String kimin(String tablo, int? id) => sorumlu(tablo, id) ?? olusturan(tablo, id) ?? ben;

  /// Bu ay kişinin aldığı portföy ve yaptığı satış (prim kaydındaki iki danışman da sayılır).
  ({int portfoy, int satis}) ayIlerleme(String kullanici, DateTime ay) {
    final s = _s;
    if (s == null) return (portfoy: 0, satis: 0);
    bool buAy(DateTime? d) => d != null && d.year == ay.year && d.month == ay.month;
    final portfoy = s.mulkler.where((m) => buAy(m.olusturma) && kimin('mulk', m.id) == kullanici).length;
    final satis =
        s.mulkler.where((m) {
          if (!m.kapandi || !buAy(m.kapanisTarih)) return false;
          return satisYapan(m).contains(kullanici);
        }).length;
    return (portfoy: portfoy, satis: satis);
  }

  // ---------------- Otomatik ekran kilidi ----------------

  /// Dakika; 0 kapalı. Ayarlanmadıysa ofis kipinde 10 dakika.
  int get otoKilitDk => int.tryParse(_ayar['oto_kilit_dk'] ?? '') ?? (ofis ? 10 : 0);

  Future<void> otoKilitAyarla(int dk) async {
    await _s!.setAyar('oto_kilit_dk', '$dk');
    notifyListeners();
  }

  // ---------------- Otomatik yedek ----------------

  void _otoYedekKur() {
    _yedekSaati?.cancel();
    _yedekSaati = Timer.periodic(const Duration(minutes: 1), (_) async {
      await otoYedekKontrol();
      final s = _s;
      if (s != null) await Drive.ornek.otoKontrol(s, this);
    });
  }

  String? _uzakYedekHata;

  /// Son otomatik yedek alınamadıysa "zaman|neden" (neden: disk | diger). Bağlı bilgisayarlarda ana bilgisayarınki.
  String? get yedekHata {
    if (bagliMod) return _uzakYedekHata;
    final h = _ayar['oto_yedek_hata'] ?? '';
    return h.isEmpty ? null : h;
  }

  bool get otoYedekAcik => _ayar['oto_yedek'] != '0';

  String get otoYedekSaat => _ayar['oto_yedek_saat'] ?? '23:00';

  /// En son geçen yedek saati (bugünkü, saat gelmediyse dünkü).
  DateTime _gunlukZaman(DateTime t) {
    final p = otoYedekSaat.split(':');
    final z = DateTime(
      t.year,
      t.month,
      t.day,
      int.tryParse(p[0]) ?? 23,
      int.tryParse(p.length > 1 ? p[1] : '0') ?? 0,
    );
    return t.isBefore(z) ? DateTime(z.year, z.month, z.day - 1, z.hour, z.minute) : z;
  }

  DateTime? _sonDeneme;

  bool _yedekte = false;

  /// Yedek alınıyor ya da geri yükleniyor.
  bool get yedekte => _yedekte;

  /// Kullanıcı klasör seçmediyse yedeklerin durduğu yerler: önce Belgeler, oraya yazılamazsa programın kendi klasörü.
  Future<List<Directory>> yedekKlasorleri() async {
    final secilen = _ayar['oto_yedek_klasor'] ?? '';
    return [
      if (secilen.isNotEmpty) Directory(secilen),
      Directory(p.join((await getApplicationDocumentsDirectory()).path, 'Compass Pro', 'Yedekler')),
      Directory(p.join((await getApplicationSupportDirectory()).path, 'yedekler')),
    ];
  }

  Future<OfisYedegi> _yedekAl(String tur, {DateTime? simdi}) async {
    final s = _s!;
    final l = await yedekKlasorleri();
    if ((_ayar['oto_yedek_klasor'] ?? '').isNotEmpty) return TamYedek.olustur(s, this, l.first, tur: tur, simdi: simdi);
    try {
      return await TamYedek.olustur(s, this, l.first, tur: tur, simdi: simdi);
    } on FileSystemException catch (e) {
      // Belgeler'e yazma engellenmiş olabilir (Windows klasör koruması); yer yoksa öteki klasör de çözmez.
      if (diskDoluMu(e)) rethrow;
      return TamYedek.olustur(s, this, l.last, tur: tur, simdi: simdi);
    }
  }

  /// Şimdi bir tam yedek alır. Alınamazsa hata yukarı gider, uyarı da kaydedilir.
  Future<OfisYedegi> yedekle({String tur = 'elle', DateTime? simdi}) async {
    if (_yedekte) throw StateError('yedek sürüyor');
    _yedekte = true;
    notifyListeners();
    try {
      final y = await _yedekAl(tur, simdi: simdi);
      await _s!.setAyar('oto_yedek_son', '${y.tarih.toIso8601String()}|${y.boyut}');
      await _s!.setAyar('son_yedek', y.tarih.toIso8601String());
      await _yedekHatasi(null);
      return y;
    } catch (e) {
      await _yedekHatasi('${DateTime.now().toIso8601String()}|${diskDoluMu(e) ? 'disk' : 'diger'}');
      rethrow;
    } finally {
      _yedekte = false;
      notifyListeners();
    }
  }

  /// Bu bilgisayardaki ofis yedekleri, en yenisi başta.
  Future<List<OfisYedegi>> yedekler() async => TamYedek.liste(await yedekKlasorleri());

  /// Ofisi yedeğe döndürür; önce o anki hâlin yedeği alınır (ofis boşsa gerekmez).
  Future<void> geriYukle(AcikYedek y, {bool simdikiParola = false}) async {
    final s = _s!;
    if (s.mulkler.isNotEmpty || s.musteriler.isNotEmpty) await yedekle(tur: 'geri');
    _yedekte = true;
    notifyListeners();
    try {
      await durdur();
      await TamYedek.geriYukle(s, this, y, simdikiParola: simdikiParola);
    } finally {
      _yedekte = false;
      await baslat(s);
    }
  }

  /// Program yeni sürümle ilk kez açıldıysa önce yedek alır, sonra sürümü yazar (kurulum buradan okur).
  Future<void> surumKontrol(String surum) async {
    final s = _s;
    if (s == null || surum.isEmpty || s.ayar['son_surum'] == surum) return;
    if (!bagliMod && (s.mulkler.isNotEmpty || s.musteriler.isNotEmpty)) {
      try {
        await yedekle(tur: 'guncelleme');
      } catch (_) {} // uyarısı kaydedildi; program açılmaya devam eder
    }
    await s.setAyar('son_surum', surum);
    try {
      await File(p.join((await getApplicationSupportDirectory()).path, 'surum.txt')).writeAsString(surum);
    } catch (e) {
      Gunluk.yaz('SÜRÜM yazılamadı HATA $e');
    }
  }

  /// Ana bilgisayar (ya da tek başına çalışan bilgisayar) her gün belirlenen saatte tam yedek alır. Bilgisayar o
  /// saatte kapalıysa açılınca alır. Alınamazsa (ör. disk dolu) herkese uyarı gider ve saatte bir yeniden denenir.
  /// Son 30 günün ve son 12 ayın yedekleri kalır.
  Future<bool> otoYedekKontrol({DateTime? simdi, bool zorla = false}) async {
    final s = _s;
    if (s == null || bagliMod || !otoYedekAcik || _yedekte) return false;
    if (!zorla && s.mulkler.isEmpty && s.musteriler.isEmpty) return false;
    final t = simdi ?? DateTime.now();
    final son = DateTime.tryParse((_ayar['oto_yedek_son'] ?? '').split('|').first);
    final hataVar = yedekHata != null;
    if (!zorla) {
      if (son != null && !son.isBefore(_gunlukZaman(t)) && !hataVar) return false;
      if (hataVar && _sonDeneme != null && t.difference(_sonDeneme!) < const Duration(hours: 1)) return false;
    }
    _sonDeneme = t;
    try {
      await yedekle(tur: 'oto', simdi: simdi);
    } catch (_) {
      return false;
    }
    for (final y in TamYedek.fazlalar(await yedekler())) {
      try {
        await y.dosya.delete();
      } catch (e) {
        Gunluk.yaz('YEDEK eskisi silinemedi HATA $e');
      }
    }
    return true;
  }

  /// Windows: 112 ERROR_DISK_FULL, 39 ERROR_HANDLE_DISK_FULL; Linux/macOS: 28 ENOSPC.
  static bool diskDoluMu(Object e) {
    final kod = e is FileSystemException ? e.osError?.errorCode : (e is OSError ? e.errorCode : null);
    return kod == 112 || kod == 39 || kod == 28;
  }

  Future<void> _yedekHatasi(String? hata) async {
    await _s?.setAyar('oto_yedek_hata', hata ?? '');
    sunucu?.yedekDurumu(hata);
    notifyListeners();
  }

  /// Kurulumda "Yeniden yükle": bu bilgisayardaki kayıtlar, hesaplar, fotoğraflar ve ofis dosyaları silinir.
  /// Yedek dosyalarına dokunulmaz.
  Future<void> herSeyiSil() async {
    final s = _s!;
    await durdur();
    _yedekSaati?.cancel();
    final pro = s.ayar['pro'];
    await _db.transaction((t) async {
      final l = await t.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'");
      for (final r in l) {
        if (r['name'] != 'android_metadata') await t.delete(r['name'] as String);
      }
    });
    if (pro != null) await s.setAyar('pro', pro);
    for (final d in [await FotoDeposu.klasor(), await dosyaKlasoru()]) {
      try {
        if (await d.exists()) await for (final f in d.list()) await f.delete(recursive: true);
      } catch (e) {
        Gunluk.yaz('SİLME klasör silinemedi HATA $e');
      }
    }
    await s.load();
    mesajlar = [];
    istekler = [];
    adlar = {};
    notifyListeners();
  }

  /// Testlerde durumu sıfırlar.
  @visibleForTesting
  Future<void> sifirla() async {
    await durdur();
    _yedekSaati?.cancel();
    mesajlar = [];
    adlar = {};
    _sorumlular = {};
    _olusturanlar = {};
    bekleyen = 0;
    hata = '';
    zarf.value = null;
  }

  /// Testlerde program yeni açılmış gibi: önceki testin kayıtları eksik hazırlığı gizlemesin.
  @visibleForTesting
  void kayitlariBirak() => _s = null;
}

/// Bu bilgisayar ana makineyken ofisin başka bir bilgisayara taşınması (yönetici koduyla istenir).
class _Tasima implements AgTasima {
  _Tasima(this.m);
  final AgMotor m;
  String _anahtar = '';
  File? _dosya;
  Map<String, Object?>? _yeni;

  Future<String> _sira() async {
    final d = m._db;
    Future<int> n(String sql) async => Sqflite.firstIntValue(await d.rawQuery(sql)) ?? 0;
    return '${await n('SELECT MAX(seq) FROM ag_degisim')}:${await n('SELECT MAX(seq) FROM ag_mesaj')}:'
        '${await n('SELECT COUNT(*) FROM ag_kullanici')}';
  }

  @override
  Future<Map<String, Object?>> hazirla() async {
    final sira = await _sira();
    final y = await m.yedekle(tur: 'geri');
    _dosya = y.dosya;
    _anahtar = Giris.tuzUret() + Giris.tuzUret();
    return {
      'anahtar': _anahtar,
      'boyut': await y.dosya.length(),
      'sira': sira,
      'cihaz': await m._cihazNo(),
      'cihazAd': Platform.localHostname,
    };
  }

  bool _tamam(Object? a) => _anahtar.isNotEmpty && a is String && OfisKodu.esit(a, _anahtar);

  @override
  Future<File?> dosya(String anahtar) async => _tamam(anahtar) ? _dosya : null;

  @override
  Future<String?> bitir(Map<String, dynamic> j, String adres) async {
    if (!_tamam(j['anahtar'])) return null;
    if (j['sira'] != await _sira()) return 'degisti';
    _anahtar = '';
    _yeni = {'adres': '$adres:${j['port']}', 'token': j['token'], 'aralik': j['aralik']};
    return 'tamam';
  }

  @override
  Future<void> devret() async {
    final y = _yeni, s = m._s;
    if (y == null || s == null) return;
    _yeni = null;
    final iz = m.sunucu!.kimlik.iz, ben = m.ben, ad = m.benAd;
    await m.durdur();
    for (final e in {
      'ag_ana_adres': '${y['adres']}',
      'ag_ana_iz': iz,
      'ag_token': '${y['token']}',
      'ag_kullanici': ben,
      'ag_ad': ad,
      'ag_rol': 'yonetici',
      'ag_yetkiler': jsonEncode(Yetki.rol('yonetici')),
      'ag_aralik': '${y['aralik']}',
      'ag_sifre_tuz': s.ayar['giris_tuz'] ?? '',
      'ag_sifre_ozet': s.ayar['giris_ozet'] ?? '',
      'ag_son_seq': '0',
      'ag_tam': '0',
      // Ofisin kimliği artık yeni ana makinede; burada ikinci kopyası kalmasın.
      'ag_sertifika': '',
      'ag_ozel_anahtar': '',
      'ag_gecici': '',
      'ag_mod': 'bagli',
    }.entries) {
      await s.setAyar(e.key, e.value);
    }
    await m.baslat(s);
    Gunluk.yaz('TAŞIMA tamam, ana makine ${y['adres']}');
  }
}
