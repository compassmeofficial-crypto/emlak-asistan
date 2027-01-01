import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent, PointerSignalEvent, kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'emsal_bank.dart' show koordinatOku;
import 'gunluk.dart';
import 'harita_onbellek.dart';
import 'ilce_bul.dart';
import 'kfe_yukle.dart' show ilceYukle;
import 'kat_bolgesi.dart';
import 'l10n.dart';
import 'matching.dart' show trFold;
import 'models.dart';
import 'screens/portfolio_screen.dart' show MulkDetailScreen;
import 'theme.dart';
import 'widgets.dart';
import 'yer_bilgisi.dart';
import 'yatay.dart';

/// Türkiye'nin kademeli 3D arazisi (tool/arazi_kademe.py). Kademe 0'da hücre 3 saniye (~90 m), her kademede iki katı.
class UcKare {
  UcKare(this.rakim, this.sinif, this.yapi, [Uint8List? ortu]) : ortu = ortu ?? Uint8List(n * n);
  static const n = 240;
  final Int16List rakim;

  /// 0-72: denizin göründüğü yön sayısı; 253 göl, 254 Türkiye dışı, 255 deniz.
  final Uint8List sinif;
  final Uint8List yapi;

  /// Arazi örtüsü (tool/arazi_kademe.py, ORTU).
  final Uint8List ortu;

  static final deniz = UcKare(Int16List(n * n), Uint8List(n * n)..fillRange(0, n * n, 255), Uint8List(n * n));

  static final bilinmeyen = UcKare(Int16List(n * n), Uint8List(n * n)..fillRange(0, n * n, 254), Uint8List(n * n));

  static UcKare coz(List<int> b) {
    final p = gzip.decode(b);
    const kat = n * n;
    final r = Int16List(kat), s = Uint8List(kat), y = Uint8List(kat), t = Uint8List(kat);
    final ortulu = p.length >= 5 * kat;
    for (var i = 0; i < n; i++) {
      var top = 0;
      for (var x = 0; x < n; x++) {
        final o = i * n + x;
        top = (top + (p[o] | (p[kat + o] << 8))) & 0xFFFF;
        r[o] = top;
        s[o] = p[2 * kat + o];
        y[o] = p[3 * kat + o];
        if (ortulu) t[o] = p[4 * kat + o];
      }
    }
    return UcKare(r, s, y, t);
  }

  /// Üst kademenin dörtte birinden büyütülür: [ds], [dx] hangi çeyrek.
  UcKare ceyrek(int ds, int dx) {
    final r = Int16List(n * n), s = Uint8List(n * n), y = Uint8List(n * n), t = Uint8List(n * n);
    for (var i = 0; i < n; i++) {
      for (var x = 0; x < n; x++) {
        final u = (ds * n ~/ 2 + i ~/ 2) * n + dx * n ~/ 2 + x ~/ 2, o = i * n + x;
        r[o] = rakim[u];
        s[o] = sinif[u];
        y[o] = yapi[u];
        t[o] = ortu[u];
      }
    }
    return UcKare(r, s, y, t);
  }
}

/// Kareleri indirir ve bellekte tutar.
class UcVeri {
  UcVeri({this.adres = YerBilgisi.kok});
  static final genel = UcVeri();
  final String adres;
  final _onbellek = <String, Future<UcKare?>>{};

  /// Ulaşılamazsa null.
  Future<UcKare?> kare(int k, int y, int x) {
    final a = '$k/$y/$x';
    final eski = _onbellek.remove(a);
    if (eski != null) return _onbellek[a] = eski;
    if (_onbellek.length > 48) _onbellek.remove(_onbellek.keys.first);
    final f = _onbellek[a] = _getir(k, y, x);
    f.then((v) {
      if (v == null) _onbellek.remove(a);
    });
    return f;
  }

  Future<UcKare?> _getir(int k, int y, int x) async {
    try {
      final (durum, b) = await HaritaOnbellek.genel.indir('$adres/arazi-veri/tr/p/$k/$y/$x.bin.gz');
      if (b != null) return await _kareCoz(b);
      if (durum != 404) return null;
      if (k >= 2) return UcKare.deniz;
      // Kademe 0 ve 1'de olmayan kare açık deniz ya da komşu ülkedir; hangisi olduğu üst kademede yazar.
      return (await kare(k + 1, y ~/ 2, x ~/ 2))?.ceyrek(y % 2, x % 2);
    } catch (e) {
      Gunluk.yaz('3D KARE $k/$y/$x okunamadı: $e');
      return null;
    }
  }

  // Çözme işleri ayrı iş parçacığında: ekran takılmasın.
  /// [p] penceresindeki kara hücrelerinin sınıfını [kat]. kattan denizin göründüğü yön sayısıyla değiştirir
  /// (tool/manzara.py; binalar hesaba katılmıştır). Ulaşılamazsa false.
  Future<bool> manzaraIsle(UcPencere p, int kat) async {
    const kn = UcKare.n;
    final yer = <(int, int)>[
      for (var y = (p.s0 / kn).floor(); y <= ((p.s0 + p.w - 1) / kn).floor(); y++)
        for (var x = (p.x0 / kn).floor(); x <= ((p.x0 + p.w - 1) / kn).floor(); x++) (y, x),
    ];
    final gelen = await Future.wait([for (final (y, x) in yer) manzaraKare(p.kademe, y, x)]);
    if (gelen.contains(null)) return false;
    for (var i = 0; i < yer.length; i++) {
      final g = gelen[i]!, ys = yer[i].$1 * kn - p.s0, xs = yer[i].$2 * kn - p.x0, kay = kat >= 5 ? kn * kn : 0;
      for (var a = math.max(0, -ys); a < kn && ys + a < p.w; a++) {
        for (var c = math.max(0, -xs); c < kn && xs + c < p.w; c++) {
          final o = (ys + a) * p.w + xs + c;
          if (p.sinif[o] <= 72) p.sinif[o] = g.isEmpty ? 0 : g[kay + a * kn + c];
        }
      }
    }
    return true;
  }

  /// 2. ve 5. kat için denizin göründüğü yön sayısı; denizi hiç görmeyen karede boş, ulaşılamazsa null.
  Future<Uint8List?> manzaraKare(int k, int y, int x) async {
    final (durum, b) = adres == YerBilgisi.kok
        ? await HaritaOnbellek.veri.al('g/$k/$y/$x.gz')
        : await HaritaOnbellek.genel.indir('$adres/arazi-veri/tr/p/g/$k/$y/$x.gz');
    if (durum == 404) return Uint8List(0);
    if (b == null) return null;
    final v = gzip.decode(b);
    return v is Uint8List ? v : Uint8List.fromList(v);
  }

  static Future<UcKare> _kareCoz(Uint8List b) => Isolate.run(() => UcKare.coz(b));

  final _hamlar = <String, Uint8List?>{};

  /// Dosyanın kendisi; olmayan ya da ulaşılamayan null.
  Future<Uint8List?> ham(String yol) async {
    if (_hamlar.containsKey(yol)) {
      final v = _hamlar.remove(yol);
      return _hamlar[yol] = v;
    }
    final (durum, b) = await HaritaOnbellek.genel.indir('$adres/arazi-veri/tr/p/$yol');
    if (durum != 200 && durum != 404) return null;
    if (_hamlar.length > 160) _hamlar.remove(_hamlar.keys.first);
    return _hamlar[yol] = b;
  }

  /// [k] kademesinde, güneybatı hücresi ([s0], [x0]) olan [w] x [w] hücre; hiçbir kareye ulaşılamazsa null.
  /// [tam]: bir kare bile eksikse null.
  Future<UcPencere?> pencere(int k, int s0, int x0, int w, {bool tam = false}) async {
    const kn = UcKare.n;
    final yer = <(int, int)>[
      for (var y = (s0 / kn).floor(); y <= ((s0 + w - 1) / kn).floor(); y++)
        for (var x = (x0 / kn).floor(); x <= ((x0 + w - 1) / kn).floor(); x++) (y, x),
    ];
    final gelen = await Future.wait([for (final (y, x) in yer) kare(k, y, x)]);
    if (gelen.every((g) => g == null) || (tam && gelen.contains(null))) return null;
    final p = UcPencere(k, s0, x0, w);
    for (var i = 0; i < yer.length; i++) {
      // İnmeyen kare deniz sanılmasın: düz ve soluk kalır.
      final g = gelen[i] ?? UcKare.bilinmeyen;
      final ys = yer[i].$1 * kn - s0, xs = yer[i].$2 * kn - x0;
      final c0 = math.max(0, -xs), c1 = math.min(kn, w - xs);
      for (var a = math.max(0, -ys); a < kn && ys + a < w; a++) {
        final o = a * kn, h = (ys + a) * w + xs;
        p.rakim.setRange(h + c0, h + c1, g.rakim, o + c0);
        p.sinif.setRange(h + c0, h + c1, g.sinif, o + c0);
        p.yapi.setRange(h + c0, h + c1, g.yapi, o + c0);
        p.ortu.setRange(h + c0, h + c1, g.ortu, o + c0);
      }
    }
    return p;
  }

  List<UcYer>? _yerler;

  /// Bütün köy ve mahalleler (arama için); ulaşılamazsa boş.
  Future<List<UcYer>> yerler() async {
    if (_yerler case final y?) return y;
    try {
      final (_, v) = await HaritaOnbellek.genel.indir('$adres/arazi-veri/tr/p/ara.json.gz');
      if (v == null) return const [];
      return _yerler = await _yerCoz(v);
    } catch (e) {
      Gunluk.yaz('3D ARAMA okunamadı: $e');
      return const [];
    }
  }

  static Future<List<UcYer>> _yerCoz(Uint8List v) => Isolate.run(() => [
        for (final i in jsonDecode(utf8.decode(gzip.decode(v))) as List)
          for (final a in (i as List).skip(1))
            UcYer(a[0] as String, i[0] as String, (a[1] as num).toDouble(), (a[2] as num).toDouble(), trFold(a[0] as String)),
      ]);

  /// Yazıya göre yerler; başlayanlar önce.
  static List<UcYer> ara(List<UcYer> yerler, String yazi, {int sinir = 6}) {
    final k = trFold(yazi).trim();
    if (k.length < 2) return const [];
    // "yalıkavak bodrum" gibi: ilk sözcükler ad, sonuncusu ilçe ya da il olabilir.
    final bosluk = k.lastIndexOf(RegExp(r'[ ,]+'));
    final tam = <UcYer>[], bas = <UcYer>[], icer = <UcYer>[];
    for (final y in yerler) {
      if (y.kucuk == k) {
        tam.add(y);
      } else if (y.kucuk.startsWith(k)) {
        bas.add(y);
      } else if (y.kucuk.contains(k) ||
          (bosluk > 1 &&
              y.kucuk.startsWith(k.substring(0, bosluk).replaceAll(',', '').trim()) &&
              trFold(y.ust).contains(k.substring(bosluk + 1)))) {
        icer.add(y);
      }
    }
    return [...tam, ...bas, ...icer].take(sinir).toList();
  }

  final _adlar = <String, List<UcAd>>{};

  Future<List<UcAd>> _adOku(String yol, List<UcAd> Function(List<Object?> v) coz) async {
    if (_adlar[yol] case final v?) return v;
    final (durum, b) = await HaritaOnbellek.genel.indir('$adres/arazi-veri/tr/p/$yol');
    if (durum != 200 && durum != 404) return const [];
    var v = const <UcAd>[];
    if (b != null) v = await _adCoz(b, yol.endsWith('.gz'), coz);
    if (_adlar.length > 60) _adlar.remove(_adlar.keys.firstWhere((a) => a != 'ad.json' && a != 'yer.json.gz'));
    return _adlar[yol] = v;
  }

  static Future<List<UcAd>> _adCoz(Uint8List b, bool gz, List<UcAd> Function(List<Object?> v) coz) =>
      Isolate.run(() => coz(jsonDecode(utf8.decode(gz ? gzip.decode(b) : b)) as List));
  static List<UcAd> _koy(List<Object?> v) => _yerlesim(v, 4);
  static List<UcAd> _yerlesim(List<Object?> v, [int? basamak]) => [
        for (final a in v.cast<List>())
          UcAd(a[0] as String, (a[1] as num).toDouble(), (a[2] as num).toDouble(), basamak ?? (a[3] as num).toInt()),
      ];
  static List<UcAd> _dogal(List<Object?> v) => [
        for (final a in v.cast<List>())
          UcAd(a[0] as String, (a[1] as num).toDouble(), (a[2] as num).toDouble(), 5,
              tur: a[3] as String, esik: (a[4] as num).toDouble()),
      ];
  static List<UcAd> _mekan(List<Object?> v) => [
        for (final a in v.cast<List>())
          UcAd(a[0] as String, (a[1] as num).toDouble(), (a[2] as num).toDouble(), 6, tur: a[3] as String, esik: 6),
      ];

  /// Bakışa göre yazılacak adlar: yerleşimler, doğal yerler, en yakında bütün mekânlar.
  Future<List<UcAd>> adlar(UcBakis b) async {
    Set<String> kareler(double pay, double adim) => {
          for (final y in {((b.enlem - pay) / adim).floor(), (b.enlem / adim).floor(), ((b.enlem + pay) / adim).floor()})
            for (final x in {((b.boylam - pay * 1.25) / adim).floor(), (b.boylam / adim).floor(), ((b.boylam + pay * 1.25) / adim).floor()})
              '$y/$x',
        };
    try {
      final v = await Future.wait([
        _adOku('ad.json', _yerlesim),
        _adOku('yer.json.gz', _dogal),
        if (b.olcek < 70)
          for (final k in kareler(0.15, 1)) _adOku('ad/$k.json', _koy),
        if (b.olcek < 130)
          for (final k in kareler(math.min(0.6, b.olcek * 0.008), 1)) _adOku('yer/$k.json.gz', _dogal),
        if (b.olcek < 7)
          for (final k in kareler(b.olcek * 0.005, 0.05)) _adOku('n/$k.json.gz', _mekan),
      ]);
      return [for (final l in v) ...l];
    } catch (x) {
      Gunluk.yaz('3D ADLAR okunamadı: $x');
      return _adlar['ad.json'] ?? const [];
    }
  }
}

/// Arama kaydı: köy ya da mahalle ve "ilçe, il".
class UcYer {
  const UcYer(this.ad, this.ust, this.enlem, this.boylam, this.kucuk);
  final String ad, ust, kucuk;
  final double enlem, boylam;
}

class UcAd {
  const UcAd(this.ad, this.enlem, this.boylam, this.basamak, {this.tur, this.esik = 0});
  final String ad;
  final double enlem, boylam;

  /// 0 büyük il, 1 il, 2 büyük ilçe, 3 ilçe, 4 köy ya da mahalle, 5 doğal yer ya da önemli yapı, 6 mekân.
  final int basamak;

  /// Yerleşimlerde null; göründüğü en uzak ölçek (m/piksel).
  final String? tur;
  final double esik;
}

/// Yerin simgesi ve rengi.
const _simgeler = <String, (IconData, Color)>{
  'havaalani': (Icons.flight_rounded, Color(0xFF2563EB)),
  'hastane': (Icons.local_hospital_rounded, Color(0xFFDC2626)),
  'universite': (Icons.school_rounded, Color(0xFF7C3AED)),
  'marina': (Icons.sailing_rounded, Color(0xFF0891B2)),
  'baraj': (Icons.water_rounded, Color(0xFF0369A1)),
  'selale': (Icons.water_drop_rounded, Color(0xFF0EA5E9)),
  'avm': (Icons.local_mall_rounded, Color(0xFFDB2777)),
  'muze': (Icons.museum_rounded, Color(0xFF92400E)),
  'kale': (Icons.castle_rounded, Color(0xFF92400E)),
  'antik': (Icons.account_balance_rounded, Color(0xFF92400E)),
  'stadyum': (Icons.stadium_rounded, Color(0xFF15803D)),
  'gar': (Icons.train_rounded, Color(0xFF334155)),
  'otogar': (Icons.directions_bus_rounded, Color(0xFF334155)),
  'iskele': (Icons.directions_boat_rounded, Color(0xFF0891B2)),
  'plaj': (Icons.beach_access_rounded, Color(0xFFD97706)),
  'magara': (Icons.landscape_rounded, Color(0xFF57534E)),
  'yeme': (Icons.restaurant_rounded, Color(0xFFEA580C)),
  'market': (Icons.shopping_cart_rounded, Color(0xFF16A34A)),
  'alisveris': (Icons.storefront_rounded, Color(0xFFDB2777)),
  'saglik': (Icons.local_pharmacy_rounded, Color(0xFFDC2626)),
  'egitim': (Icons.school_rounded, Color(0xFF7C3AED)),
  'konaklama': (Icons.hotel_rounded, Color(0xFF4F46E5)),
  'kultur': (Icons.attractions_rounded, Color(0xFF92400E)),
  'spor': (Icons.sports_soccer_rounded, Color(0xFF15803D)),
  'resmi': (Icons.account_balance_rounded, Color(0xFF475569)),
  'banka': (Icons.account_balance_wallet_rounded, Color(0xFF0F766E)),
  'park': (Icons.park_rounded, Color(0xFF15803D)),
  'arac': (Icons.directions_car_rounded, Color(0xFF475569)),
  'cami': (Icons.mosque_rounded, Color(0xFF0F766E)),
  'kilise': (Icons.church_rounded, Color(0xFF57534E)),
  'havra': (Icons.synagogue_rounded, Color(0xFF57534E)),
  'ulasim': (Icons.directions_bus_rounded, Color(0xFF2563EB)),
  'akaryakit': (Icons.local_gas_station_rounded, Color(0xFFB45309)),
};

/// Kamera: bakılan nokta, 1 pikselin karşılığı (m), yön (radyan, 0 kuzey) ve eğim (radyan, pi/2 tepeden).
class UcBakis {
  const UcBakis(this.enlem, this.boylam, this.olcek, this.yon, this.egim);
  final double enlem, boylam, olcek, yon, egim;

  /// Uzaktan bakınca dağlar kaybolmasın diye yükseklik daha çok büyütülür.
  double get abarti => (1.5 * math.pow(olcek / 10, 0.36)).clamp(1.5, 13.0).toDouble();
  double get mx => 111320 * math.cos(enlem * math.pi / 180);
  static const my = 110574.0;

  /// Hücresi 1,8-3,6 piksel olan kademe. Sıfırın altında yükseklik kademe 0'dan büyütülür, çizgiler incelir.
  /// Ekrandaki kademe [k] iken gereken; sınırda gidip gelmesin diye biraz esner.
  int kademeyle(int k) {
    final hucre = 92.1 * math.pow(2, k) / olcek;
    return hucre >= 1.5 && hucre <= 4.3 ? k : kademe;
  }

  int get kademe => (math.log(olcek * 3.6 / 92.1) / math.ln2).floor().clamp(-4, 6);
}

/// Kare hücreli arazi parçası; satır 0 güney, sütun 0 batı.
class UcPencere {
  UcPencere(this.kademe, this.s0, this.x0, this.w)
      : rakim = Int16List(w * w),
        sinif = Uint8List(w * w)..fillRange(0, w * w, 255),
        yapi = Uint8List(w * w),
        ortu = Uint8List(w * w);
  final int kademe, s0, x0, w;
  final Int16List rakim;
  final Uint8List sinif, yapi, ortu;

  double get hucre => (1 << kademe) / 1200;

  /// Hücre ortaları arasında yumuşatılmış yükseklik.
  double yukseklik(double e, double b) {
    final s = e / hucre - s0 - 0.5, x = b / hucre - x0 - 0.5;
    final i = s.floor(), j = x.floor();
    if (i < 0 || j < 0 || i >= w - 1 || j >= w - 1) return 0;
    final fs = s - i, fx = x - j, o = i * w + j;
    return (rakim[o] * (1 - fx) + rakim[o + 1] * fx) * (1 - fs) + (rakim[o + w] * (1 - fx) + rakim[o + w + 1] * fx) * fs;
  }
}

/// Arazinin üstüne serilen resim: renkler, ışık, su, yollar, sokaklar ve binalar.
class UcResim {
  static const _basamak = [0.0, 60, 250, 600, 1100, 1800, 2600, 3300];
  static const _renk = [
    0xA9B06C, 0x86A05C, 0x6B8652, 0x8B8A5E, 0xA8946C, 0x9C8468, 0xC9C0B2, 0xF7F7F5, //
  ];
  static const manzaraRenkleri = {
    'yok': Color(0xFFC4CAD2),
    'az': Color(0xFFFAE8AA),
    'orta': Color(0xFFF0963C),
    'yuksek': Color(0xFFC82D3C),
  };


  static const _ortuRengi = [
    0x000000, 0x4A7440, 0xCDBB7C, 0x93A75E, 0xA3BB70, 0x8C9458, 0xAFA654, 0xDDD3C6, 0xDCC8BA, 0xC2BBC6, 0x7DB362, 0xB5A08A, 0xF1E1B2,
    0x82AB90, 0xF2F7FA, //
  ];
  static const _ortuGucu = [0.0, 0.72, 0.55, 0.6, 0.55, 0.5, 0.6, 0.35, 0.4, 0.55, 0.65, 0.6, 0.9, 0.55, 0.9];

  /// [p] penceresinin ([bs], [bx]) hücresinden başlayan ve [boy] hücre süren kare bölümünü [son] piksel olarak çizer;
  /// ilk satır güneydir. [cizgi]: yolların okunacağı kademe; [sokak], [bina]: sokaklar ve binaların tabanı da çizilir.
  /// [kademe] verilirse o pencerenin yükseklik ağı ve ayağa kalkacak binaları da hazırlanır.
  static Future<(ui.Image, UcIsSonucu)> ciz(UcVeri v, UcPencere p,
      {required double bs,
      required double bx,
      required double boy,
      required int son,
      required bool solma,
      required bool manzara,
      required double abarti,
      required double enlem,
      required int cizgi,
      required bool sokak,
      required bool bina,
      (int, int, int)? kademe}) async {
    final h = p.hucre;
    final g0 = (p.s0 + bs) * h, b0 = (p.x0 + bx) * h, en = boy * h; // güney, batı, kenar (derece)
    final yollar = <(String, double, int, int)>[];
    void ekle(String kok, double kare) {
      for (var y = (g0 / kare).floor(); y <= ((g0 + en) / kare).floor(); y++) {
        for (var x = (b0 / kare).floor(); x <= ((b0 + en) / kare).floor(); x++) {
          yollar.add(('$kok/$y/$x.gz', kare, y, x));
        }
      }
    }

    ekle('c/$cizgi', 0.2 * (1 << cizgi));
    if (sokak) ekle('t', 0.05);
    if (bina) ekle('b', 0.05);
    final ham = await Future.wait([for (final y in yollar) v.ham(y.$1)]);
    final s = await UcIs(
      p: p,
      bs: bs,
      bx: bx,
      son: son,
      adim: boy / (son ~/ 2),
      ex: abarti / (2 * h * 111320 * math.cos(enlem * math.pi / 180)),
      ey: abarti / (2 * h * UcBakis.my),
      manzara: manzara,
      solma: solma,
      bina: bina,
      pm: son / (en * UcBakis.my),
      cizgi: cizgi,
      guney: g0,
      bati: b0,
      en: en,
      ag: kademe,
      kareler: [
        for (var i = 0; i < ham.length; i++)
          if (ham[i] case final b?)
            UcDosya(b, yollar[i].$2 / en * son, (yollar[i].$4 * yollar[i].$2 - b0) / en * son,
                (yollar[i].$3 * yollar[i].$2 - g0) / en * son, yollar[i].$3, yollar[i].$4, yollar[i].$1.startsWith('b/')),
      ],
    ).calistir();
    final bitti = Completer<ui.Image>();
    ui.decodeImageFromPixels(s.piksel, son, son, ui.PixelFormat.rgba8888, bitti.complete);
    return (await bitti.future, s);
  }

  // Tür: (renk, en az kalınlık, gerçek genişlik m, kenar rengi)
  static const _stil = <int, (int, double, double, int?)>{
    43: (0xFF6FB6DA, 1.0, 3, null),
    42: (0xFF5AAAD6, 1.5, 5, null),
    41: (0xFF4A9FCF, 2.2, 9, null),
    40: (0xFF3F97CB, 3.4, 22, null),
    24: (0xAACBB68C, 1.2, 3, null),
    23: (0xCCE0D5C0, 1.1, 2.2, null),
    22: (0xFFEDE4D3, 1.6, 6, null),
    21: (0xFFF1EBDF, 1.4, 4.5, null),
    20: (0xFFFBF8F1, 1.8, 7, 0x88A08F78),
    6: (0xFFF7F0DF, 2.0, 7.5, 0x889C8A6C),
    5: (0xFFFFF6DC, 2.6, 9, 0xAA94805E),
    11: (0xFFF8D48A, 2.4, 7, 0xAA8A6A35),
    4: (0xFFFFEBAA, 3.4, 11, 0xCC8F7440),
    3: (0xFFFFD877, 4.2, 14, 0xCC8A6A30),
    2: (0xFFF9BE58, 5.0, 18, 0xDD83561C),
    1: (0xFFF08A3C, 5.6, 24, 0xEE7A3D12),
    31: (0xFF7A6E9A, 1.8, 4, null),
    30: (0xFF4B5563, 2.2, 5, null),
  };

  /// Çizgileri ve bina tabanlarını [px] resmine (g x g, ön çarpımlı RGBA) işler. Ekran kartı kullanılmaz ki
  /// harita kaydırılırken takılmasın. [pm]: bir metre kaç piksel.
  static void cizgiler(Uint8List px, int g, Map<int, Float32List> v, double pm, bool manzara, int kademe) {
    final f = UcFirca(px, g);
    // Uzaktan bakınca yollar araziyi örtmesin.
    final ince = kademe >= 5 ? 0.5 : kademe == 4 ? 0.62 : kademe == 3 ? 0.8 : 1.0;
    void hat(int t, {bool kenar = false}) {
      final n = v[t];
      final (renk, enAz, m, kr) = _stil[t]!;
      if (n == null || (kenar && kr == null)) return;
      final k = math.max(enAz * ince, m * pm);
      f.hat(n, kenar ? k + math.max(1.6 * ince, k * 0.28) : k, kenar ? kr! : renk);
    }

    for (final t in const [43, 42, 41, 40]) {
      hat(t);
    }
    if (manzara) {
      for (final t in const [4, 3, 2, 1]) {
        hat(t);
      }
      return;
    }
    for (final t in const [24, 23, 22, 21]) {
      hat(t);
    }
    hat(20, kenar: true);
    hat(20);
    if (v[90] case final b?) {
      f.ucgenler(b, 1.4, -1.4, 0x55302418);
      f.ucgenler(b, 0, 0, 0xFFC08A6A);
    }
    const buyuk = [6, 5, 11, 4, 3, 2, 1];
    for (final t in buyuk) {
      hat(t, kenar: true);
    }
    for (final t in buyuk) {
      hat(t);
    }
    hat(31);
    hat(30);
  }

  /// Çizgi karelerini (tool/katman.py) ve binaları (tool/bina.py) resmin piksellerine çevirir: tür -> doğru parçaları;
  /// 90 -> bina üçgenleri.
  static Map<int, Float32List> coz(List<UcDosya> kareler, double son) {
    final out = <int, List<double>>{};
    for (final UcDosya(:ham, :kenar, :sol, :alt, :bina) in kareler) {
      final b = gzip.decode(ham);
      final d = ByteData.sublistView(b is Uint8List ? b : Uint8List.fromList(b));
      final n = d.lengthInBytes ~/ 2, k = kenar / 16384;
      int v(int i) => d.getInt16(2 * i, Endian.little);
      var i = 0;
      if (bina) {
        final o = out[90] ??= [];
        for (; i + 6 < n; i += 7) {
          final x = sol + v(i) * k, y = alt + v(i + 1) * k;
          if (x < -20 || y < -20 || x > son + 20 || y > son + 20) continue;
          final ux = v(i + 2) * k, uy = v(i + 3) * k, wx = v(i + 4) * k, wy = v(i + 5) * k;
          o
            ..add(x)..add(y)..add(x + ux)..add(y + uy)..add(x + ux + wx)..add(y + uy + wy)
            ..add(x)..add(y)..add(x + ux + wx)..add(y + uy + wy)..add(x + wx)..add(y + wy);
        }
        continue;
      }
      while (i + 1 < n) {
        final t = v(i), adet = v(i + 1);
        i += 2;
        final o = out[t] ??= [];
        var x = sol + v(i) * k, y = alt + v(i + 1) * k;
        i += 2;
        for (var q = 1; q < adet; q++, i += 2) {
          final x2 = x + v(i) * k, y2 = y + v(i + 1) * k;
          if (math.max(x, x2) > -8 && math.max(y, y2) > -8 && math.min(x, x2) < son + 8 && math.min(y, y2) < son + 8) {
            o..add(x)..add(y)..add(x2)..add(y2);
          }
          x = x2;
          y = y2;
        }
      }
    }
    return {
      for (final e in out.entries)
        if (e.value.isNotEmpty) e.key: Float32List.fromList(e.value),
    };
  }

  /// İki katına büyütür (yumuşak geçişli).
  static Uint8List buyut(Uint8List a, int g) {
    final n = g * 2, out = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      final y0 = y >> 1, y1 = (y.isOdd ? y0 + 1 : y0 - 1).clamp(0, g - 1);
      final s0 = y0 * g, s1 = y1 * g;
      for (var x = 0; x < n; x++) {
        final x0 = x >> 1, x1 = (x.isOdd ? x0 + 1 : x0 - 1).clamp(0, g - 1);
        final a0 = (s0 + x0) * 4, a1 = (s0 + x1) * 4, b0 = (s1 + x0) * 4, b1 = (s1 + x1) * 4, o = (y * n + x) * 4;
        for (var c = 0; c < 4; c++) {
          out[o + c] = (9 * a[a0 + c] + 3 * a[a1 + c] + 3 * a[b0 + c] + a[b1 + c] + 8) >> 4;
        }
      }
    }
    return out;
  }

  /// Kutu ortalaması (yarıçap [c]), iki yönde.
  static Float32List _yay(Float32List a, int m, int c) {
    var g = a;
    for (var yon = 0; yon < 2; yon++) {
      final o = Float32List(m * m), adim = yon == 0 ? 1 : m, sira = yon == 0 ? m : 1;
      for (var q = 0; q < m; q++) {
        final bas = q * sira;
        var t = g[bas] * c;
        for (var i = 0; i <= c; i++) {
          t += g[bas + math.min(i, m - 1) * adim];
        }
        for (var i = 0; i < m; i++) {
          o[bas + i * adim] = t / (2 * c + 1);
          t += g[bas + math.min(m - 1, i + c + 1) * adim] - g[bas + math.max(0, i - c) * adim];
        }
      }
      g = o;
    }
    return g;
  }

  /// [g] x [g] piksel, ön çarpımlı RGBA, ilk satır güney; her piksel [adim] hücredir. Işık kuzeybatıdan gelir;
  /// [solma] ise kenarlar saydamlaşıp sise karışır. [yakin]: binalar ayrıca çizildiği için yapılaşma soluk boyanır.
  static Uint8List boya(UcPencere p, double bs, double bx, double adim, int g, double ex, double ey,
      {required bool manzara, required bool solma, bool yakin = false}) {
    final m = p.w, r = p.rakim, s = p.sinif, yp = p.yapi;
    final out = Uint8List(g * g * 4);
    final palet = Float32List(341 * 3);
    for (var h = 0; h <= 340; h++) {
      final v = math.min(h * 10.0, 3300.0);
      var i = 1;
      while (v > _basamak[i]) {
        i++;
      }
      final t = (v - _basamak[i - 1]) / (_basamak[i] - _basamak[i - 1]);
      for (var c = 0; c < 3; c++) {
        final k = 16 - 8 * c;
        palet[h * 3 + c] = ((_renk[i - 1] >> k) & 255) * (1 - t) + ((_renk[i] >> k) & 255) * t;
      }
    }
    final mr = [for (final c in manzaraRenkleri.values) [c.r * 255, c.g * 255, c.b * 255]];
    // Hücre renkleri ve maskeler
    final R = Float32List(m * m), G = Float32List(m * m), B = Float32List(m * m), kara = Float32List(m * m);
    for (var y = 0; y < m; y++) {
      for (var x = 0; x < m; x++) {
        final i = y * m + x, c = s[i];
        if (c == 255 || c == 253) continue;
        kara[i] = 1;
        final gx = (r[x < m - 1 ? i + 1 : i] - r[x > 0 ? i - 1 : i]) * ex;
        final gy = (r[y < m - 1 ? i + m : i] - r[y > 0 ? i - m : i]) * ey;
        final isik = ((gx * 0.6 - gy * 0.4 + 0.72) / math.sqrt(1 + gx * gx + gy * gy)).clamp(0.05, 1.25);
        double a, b, d;
        final k = 0.42 + 0.76 * isik;
        final h = (r[i] / 10).round().clamp(0, 340) * 3;
        if (c == 254) {
          // Türkiye dışı: aynı renklerin solgunu
          a = 104 * 0.62 + palet[h] * 0.38;
          b = 122 * 0.62 + palet[h + 1] * 0.38;
          d = 138 * 0.62 + palet[h + 2] * 0.38;
        } else if (manzara) {
          final q = mr[YerBilgisi.manzaraBasamagi(c)];
          (a, b, d) = (q[0], q[1], q[2]);
        } else {
          final ort = p.ortu[i] < _ortuRengi.length ? p.ortu[i] : 0;
          final o = _ortuGucu[ort], or = _ortuRengi[ort];
          a = palet[h] + (((or >> 16) & 255) - palet[h]) * o;
          b = palet[h + 1] + (((or >> 8) & 255) - palet[h + 1]) * o;
          d = palet[h + 2] + ((or & 255) - palet[h + 2]) * o;
          final y = math.min(yp[i] / 20, 1.0) * (yakin ? 0.35 : 0.8);
          a += (242 - a) * y;
          b += (235 - b) * y;
          d += (224 - d) * y;
        }
        R[i] = a * k;
        G[i] = b * k;
        B[i] = d * k;
      }
    }
    final kiyi = _yay(kara, m, 1), sig = _yay(_yay(kara, m, 3), m, 3);
    final yari = g / 2;
    for (var y = 0; y < g; y++) {
      final fy = (bs + (y + 0.5) * adim - 0.5).clamp(0.0, m - 1.001), y0 = fy.floor(), ty = fy - y0;
      final dy = (y - yari).abs() / yari, dy4 = dy * dy * dy * dy;
      for (var x = 0; x < g; x++) {
        var al = 1.0;
        if (solma) {
          final dx = (x - yari).abs() / yari;
          final uz = math.sqrt(math.sqrt(dx * dx * dx * dx + dy4));
          if (uz >= 1) continue;
          final alfa = uz < 0.8 ? 1.0 : (1 - uz) * 5;
          al = alfa * alfa * (3 - 2 * alfa);
        }
        final fx = (bx + (x + 0.5) * adim - 0.5).clamp(0.0, m - 1.001), x0 = fx.floor(), tx = fx - x0;
        final i = y0 * m + x0;
        final w0 = (1 - tx) * (1 - ty), w1 = tx * (1 - ty), w2 = (1 - tx) * ty, w3 = tx * ty;
        final l = kiyi[i] * w0 + kiyi[i + 1] * w1 + kiyi[i + m] * w2 + kiyi[i + m + 1] * w3;
        final si = sig[i] * w0 + sig[i + 1] * w1 + sig[i + m] * w2 + sig[i + m + 1] * w3;
        // Su: kıyıda turkuaz, açıkta lacivert
        final t = math.min(1.0, si * 2.4);
        var a = 18 + 62 * t * t, b = 66 + 122 * t, d = 114 + 86 * t;
        var w = ((l - 0.34) / 0.26).clamp(0.0, 1.0);
        if (w > 0) {
          final v0 = w0 * kara[i], v1 = w1 * kara[i + 1], v2 = w2 * kara[i + m], v3 = w3 * kara[i + m + 1];
          final v = v0 + v1 + v2 + v3;
          if (v < 0.02) {
            w = 0;
          } else {
            a += ((R[i] * v0 + R[i + 1] * v1 + R[i + m] * v2 + R[i + m + 1] * v3) / v - a) * w;
            b += ((G[i] * v0 + G[i + 1] * v1 + G[i + m] * v2 + G[i + m + 1] * v3) / v - b) * w;
            d += ((B[i] * v0 + B[i + 1] * v1 + B[i + m] * v2 + B[i + m + 1] * v3) / v - d) * w;
          }
        }
        final o = (y * g + x) * 4;
        out[o] = (math.min(a, 255) * al).round();
        out[o + 1] = (math.min(b, 255) * al).round();
        out[o + 2] = (math.min(d, 255) * al).round();
        out[o + 3] = (255 * al).round();
      }
    }
    return out;
  }
}

/// Bir çizgi ya da bina karesi: dosyası, resimdeki kenarı ve sol alt köşesi (piksel), satırı ve sütunu.
class UcDosya {
  const UcDosya(this.ham, this.kenar, this.sol, this.alt, this.y, this.x, this.bina);
  final Uint8List ham;
  final double kenar, sol, alt;
  final int y, x;
  final bool bina;
}

class UcIsSonucu {
  const UcIsSonucu(this.piksel, this.ag, this.yapilar, this.denizGorur);
  final Uint8List piksel;
  final Float32List? ag, yapilar;
  final bool denizGorur;
}

/// Bir pencerenin bütün hazırlığı. Uzun sürdüğü için ayrı iş parçacığında çalışır.
class UcIs {
  UcIs(
      {required this.p,
      required this.bs,
      required this.bx,
      required this.son,
      required this.adim,
      required this.ex,
      required this.ey,
      required this.manzara,
      required this.solma,
      required this.bina,
      required this.pm,
      required this.cizgi,
      required this.guney,
      required this.bati,
      required this.en,
      required this.ag,
      required this.kareler});
  final UcPencere p;
  final double bs, bx, adim, ex, ey, pm, guney, bati, en;
  final int son, cizgi;
  final bool manzara, solma, bina;

  /// Yükseklik ağı istenen pencere: (kademe, satır, sütun).
  final (int, int, int)? ag;
  final List<UcDosya> kareler;

  Future<UcIsSonucu> calistir() => Isolate.run(yap);

  UcIsSonucu yap() {
    final g = son ~/ 2;
    final px = UcResim.buyut(UcResim.boya(p, bs, bx, adim, g, ex, ey, manzara: manzara, solma: solma, yakin: bina), g);
    try {
      UcResim.cizgiler(px, son, UcResim.coz(kareler, son.toDouble()), pm, manzara, cizgi);
    } on Object {
      // Bozuk dosya: arazi çizgisiz gösterilir.
    }
    return UcIsSonucu(
        px,
        ag == null ? null : _ag(ag!),
        ag == null || !bina || manzara ? null : UcYapilar.coz([for (final k in kareler) if (k.bina) k], p, guney, bati, en),
        p.sinif.any((c) => c > 0 && c <= 72));
  }

  Float32List _ag((int, int, int) a) {
    final (k, s0, x0) = a;
    const m = UcAlan.m, n = UcAlan.n;
    final out = Float32List(n * n), r = p.rakim, h = UcAlan.hucreBoyu(k);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (k < 0) {
          out[y * n + x] = p.yukseklik((s0 + y * 2 + 0.5) * h, (x0 + x * 2 + 0.5) * h);
          continue;
        }
        // Doruk ezilmesin diye hücrenin kendisi ağır basar.
        final i = y * 2 * m + x * 2;
        final u = y > 0 && y < n - 1 && x > 0 && x < n - 1;
        out[y * n + x] = u ? 0.5 * r[i] + 0.125 * (r[i - 1] + r[i + 1] + r[i - m] + r[i + m]) : r[i].toDouble();
      }
    }
    return out;
  }
}

/// Resme çizgi ve üçgen boyar. Aynı renkteki parçalar üst üste binince koyulaşmaz; resmin saydam yerine boya değmez.
class UcFirca {
  UcFirca(this.px, this.g)
      : _kap = Uint8List(g * g),
        _degen = Int32List(g * g);
  final Uint8List px;
  final int g;
  final Uint8List _kap;
  final Int32List _degen;
  int _n = 0;

  void _koy(int i, int k) {
    final e = _kap[i];
    if (e == 0) _degen[_n++] = i;
    if (k > e) _kap[i] = k;
  }

  void _boya(int renk) {
    final a = (renk >> 24) & 255, r = (renk >> 16) & 255, gg = (renk >> 8) & 255, b = renk & 255;
    for (var q = 0; q < _n; q++) {
      final i = _degen[q], o = i * 4, da = px[o + 3];
      final k = _kap[i] * a ~/ 255, t = 255 - k, u = k * da;
      px[o] = (r * u ~/ 255 + px[o] * t) ~/ 255;
      px[o + 1] = (gg * u ~/ 255 + px[o + 1] * t) ~/ 255;
      px[o + 2] = (b * u ~/ 255 + px[o + 2] * t) ~/ 255;
      _kap[i] = 0;
    }
    _n = 0;
  }

  /// [d]: x1, y1, x2, y2, ...; uçları yuvarlak, [kalinlik] piksel.
  void hat(Float32List d, double kalinlik, int renk) {
    final r = kalinlik / 2, dis = r + 0.5, dis2 = dis * dis, ic = math.max(0.0, r - 0.5), ic2 = ic * ic;
    final guc = kalinlik < 1 ? kalinlik : 1.0;
    for (var i = 0; i + 3 < d.length; i += 4) {
      final ax = d[i], ay = d[i + 1], vx = d[i + 2] - ax, vy = d[i + 3] - ay;
      final boy = math.sqrt(vx * vx + vy * vy);
      // Uzun eğik çizginin kutusu boşuna taranmasın diye parçalanır.
      final adet = math.max(1, (boy / 20).ceil());
      final dx = vx / adet, dy = vy / adet, l2 = dx * dx + dy * dy;
      for (var q = 0; q < adet; q++) {
        final x0 = ax + dx * q, y0 = ay + dy * q, x1 = x0 + dx, y1 = y0 + dy;
        final sol = math.max(0, (math.min(x0, x1) - dis).floor()), sag = math.min(g - 1, (math.max(x0, x1) + dis).ceil());
        final alt = math.max(0, (math.min(y0, y1) - dis).floor()), ust = math.min(g - 1, (math.max(y0, y1) + dis).ceil());
        for (var y = alt; y <= ust; y++) {
          final py = y + 0.5 - y0;
          for (var x = sol; x <= sag; x++) {
            final pq = x + 0.5 - x0;
            var t = l2 == 0 ? 0.0 : (pq * dx + py * dy) / l2;
            t = t < 0 ? 0 : t > 1 ? 1 : t;
            final ex = pq - t * dx, ey = py - t * dy, u2 = ex * ex + ey * ey;
            if (u2 >= dis2) continue;
            _koy(y * g + x, ((u2 <= ic2 ? 1.0 : math.min(1.0, dis - math.sqrt(u2))) * guc * 255).round());
          }
        }
      }
    }
    _boya(renk);
  }

  /// [d]: üçgenlerin köşeleri; [kx], [ky] kaydırılır.
  void ucgenler(Float32List d, double kx, double ky, int renk) {
    for (var i = 0; i + 5 < d.length; i += 6) {
      final ax = d[i] + kx, ay = d[i + 1] + ky, bx = d[i + 2] + kx, by = d[i + 3] + ky, cx = d[i + 4] + kx, cy = d[i + 5] + ky;
      final alan = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
      if (alan == 0) continue;
      final y = alan > 0 ? 1.0 : -1.0;
      final sol = math.max(0, math.min(ax, math.min(bx, cx)).floor()), sag = math.min(g - 1, math.max(ax, math.max(bx, cx)).ceil());
      final alt = math.max(0, math.min(ay, math.min(by, cy)).floor()), ust = math.min(g - 1, math.max(ay, math.max(by, cy)).ceil());
      for (var q = alt; q <= ust; q++) {
        final py = q + 0.5;
        for (var x = sol; x <= sag; x++) {
          final p = x + 0.5;
          if (((bx - ax) * (py - ay) - (by - ay) * (p - ax)) * y < 0 ||
              ((cx - bx) * (py - by) - (cy - by) * (p - bx)) * y < 0 ||
              ((ax - cx) * (py - cy) - (ay - cy) * (p - cx)) * y < 0) {
            continue;
          }
          _koy(q * g + x, 255);
        }
      }
    }
    _boya(renk);
  }
}

/// Penceredeki binalar (tool/bina.py). Boyu yazmayan binanınki tahmindir.
class UcYapilar {
  const UcYapilar(this.guney, this.bati, this.veri);

  /// Pencerenin güneybatı köşesi (derece).
  final double guney, bati;

  /// Bina başına [boy] değer: orta x, y; yarım kenar vektörleri ux, uy, wx, wy (m, güneybatı köşeye göre);
  /// tabanın rakımı; yükseklik (m); çatı türü ve tonu.
  final Float32List veri;
  static const boy = 9;
  int get adet => veri.length ~/ boy;

  static Float32List coz(List<UcDosya> kareler, UcPencere p, double guney, double bati, double en) {
    final mx = 111320 * math.cos((guney + en / 2) * math.pi / 180);
    const my = UcBakis.my, k = 0.05 / 16384;
    final out = <double>[];
    for (final UcDosya(:ham, y: ky, x: kx) in kareler) {
      final h = gzip.decode(ham);
      final d = ByteData.sublistView(h is Uint8List ? h : Uint8List.fromList(h));
      final n = d.lengthInBytes ~/ 14;
      int v(int i) => d.getInt16(2 * i, Endian.little);
      for (var i = 0; i < n; i++) {
        final o = i * 7;
        final ux = v(o + 2) * k / 2, uy = v(o + 3) * k / 2, wx = v(o + 4) * k / 2, wy = v(o + 5) * k / 2;
        final bo = kx * 0.05 + v(o) * k + ux + wx, e = ky * 0.05 + v(o + 1) * k + uy + wy;
        if (e < guney || bo < bati || e > guney + en || bo > bati + en) continue;
        final alan = 4 * (ux * wy - uy * wx).abs() * mx * my;
        final s = (e / p.hucre).floor() - p.s0, x = (bo / p.hucre).floor() - p.x0;
        final ic = s >= 0 && x >= 0 && s < p.w && x < p.w;
        final yogun = ic ? p.yapi[s * p.w + x] : 0, ortu = ic ? p.ortu[s * p.w + x] : 0;
        final yh = v(o + 6);
        var boyu = yh > 0 ? yh / 10 : yh < 0 ? -yh * 3.0 + 0.6 : tahmin(alan, yogun, ortu, v(o) + v(o + 1));
        // Geniş yapıda yazan boy içindeki kulenindir; bütün alan o kadar yükselmez.
        if (alan > 4000 && boyu > 40) boyu = 14;
        // Çatı: 0 kiremit (küçük ev), 1 açık (apartman), 2 gri (sanayi, büyük yapı)
        final cati = ortu == 9 || alan > 2500 ? 2.0 : boyu > 9.5 ? 1.0 : 0.0;
        // Yön vektörleri saat yönünün tersine dizilir ki duvarların dışı bilinsin.
        final ters = ux * wy - uy * wx < 0;
        out
          ..add((bo - bati) * mx)..add((e - guney) * my)
          ..add((ters ? wx : ux) * mx)..add((ters ? wy : uy) * my)..add((ters ? ux : wx) * mx)..add((ters ? uy : wy) * my)
          ..add(p.yukseklik(e, bo))..add(boyu)..add(cati + ((v(o) ^ v(o + 1)) & 7) / 16);
      }
    }
    return Float32List.fromList(out);
  }

  /// Boyu bilinmeyen bina: taban alanı (m2) ve çevrenin sıklığından (%).
  static double tahmin(double alan, int yogun, int ortu, int tohum) {
    final oynama = ((tohum * 7919) & 3) * 0.75; // hepsi aynı boyda durmasın
    if (ortu == 9) return 7.5 + oynama;
    if (alan < 45) return 3.0;
    if (alan > 1500) return 9 + oynama;
    if (alan < 130) return (yogun > 28 ? 9.0 : 5.0) + oynama;
    return (yogun > 28 ? 14.5 : yogun > 14 ? 10.5 : 7.0) + oynama;
  }
}

/// Bakılan yerin çevresindeki arazi: seyrek bir yükseklik ağı ve üstüne serilen ince resim.
class UcAlan {
  UcAlan._(this.kademe, this.s0, this.x0, this.rakim, this.resim, this.kat, this.denizGorur, this.yapilar);

  /// Pencerenin hücre sayısı; ağın bir gözü iki hücredir ([n] köşe), resim hücre başına dört pikseldir.
  static const m = 481, n = 241;
  final int kademe, s0, x0;

  /// Ağ köşelerinin yüksekliği (n x n).
  final Float32List rakim;
  final ui.Image resim;
  /// 0: arazi; 2 ya da 5: o kattan deniz manzarası.
  final int kat;

  /// Pencerede denizi gören yer var mı; yoksa manzara düğmesi çıkmaz.
  final bool denizGorur;

  /// Yakında ayağa kalkan binalar.
  final UcYapilar? yapilar;

  static double hucreBoyu(int k) => math.pow(2, k) / 1200;
  double get hucre => hucreBoyu(kademe);

  /// Bir hücre [b] bakışında kaç piksel.
  double piksel(UcBakis b) => 92.1 * math.pow(2, kademe) / b.olcek;

  /// Noktanın pencere ortasından uzaklığı; 1 kenar.
  double _uzak(double e, double b) {
    final dy = (e / hucre - s0 - m / 2).abs() / (m / 2), dx = (b / hucre - x0 - m / 2).abs() / (m / 2);
    return math.sqrt(math.sqrt(dx * dx * dx * dx + dy * dy * dy * dy));
  }

  /// Bakılan yer pencerenin solmamış bölümünde mi.
  bool icerir(UcBakis b) => _uzak(b.enlem, b.boylam) < 0.78;

  /// Ekranın bakılan yerden aşağısını boşluk bırakmadan kaplar mı.
  bool doldurur(UcBakis b, Size s) {
    final iz = UcIzdusum(b, s);
    for (final p in [Offset(0, s.height), Offset(s.width, s.height), Offset(0, iz.my), Offset(s.width, iz.my)]) {
      final (e, bo) = iz.zemin(p);
      if (_uzak(e, bo) > 0.78) return false;
    }
    return true;
  }

  /// Pencerenin güneybatı köşesi. Uzak taraf dolsun diye bakılan yönde biraz ileri kaydırılır.
  static (int, int) kose(UcBakis b, int k) {
    final h = hucreBoyu(k);
    const ileri = 40;
    return (
      (b.enlem / h + ileri * math.cos(b.yon)).floor() - m ~/ 2,
      (b.boylam / h + ileri * math.sin(b.yon) / math.cos(b.enlem * math.pi / 180)).floor() - m ~/ 2,
    );
  }

  /// Hiçbir kareye ulaşılamazsa null.
  static Future<UcAlan?> getir(UcVeri v, UcBakis b, {required int kat, int? kademe}) async {
    final k = kademe ?? b.kademe, kk = math.max(0, k);
    final (s0, x0) = kose(b, k);
    // Kademe 0'ın altında aynı yerin kademe 0 hücreleri alınır.
    final f = math.pow(2, k - kk).toDouble();
    final ps = (s0 * f).floor() - 2, px = (x0 * f).floor() - 2;
    final p = await v.pencere(kk, k < 0 ? ps : s0, k < 0 ? px : x0, k < 0 ? (m * f).ceil() + 5 : m);
    if (p == null || (kat > 0 && !await v.manzaraIsle(p, kat))) return null;
    final (resim, s) = await UcResim.ciz(v, p,
        bs: k < 0 ? s0 * f - ps : 0,
        bx: k < 0 ? x0 * f - px : 0,
        boy: m * f,
        son: m * 4,
        solma: true,
        manzara: kat > 0,
        abarti: b.abarti,
        enlem: b.enlem,
        cizgi: kk,
        sokak: k <= -2,
        bina: k <= -3,
        kademe: (k, s0, x0));
    final h = hucreBoyu(k);
    return UcAlan._(k, s0, x0, s.ag!, resim, kat, s.denizGorur,
        s.yapilar == null ? null : UcYapilar(s0 * h, x0 * h, s.yapilar!));
  }

  /// Ad, arazinin görünen bölümünde mi.
  bool icinde(UcAd y) => kapsar(y.enlem, y.boylam);
  bool kapsar(double e, double b) => (e / hucre - s0 - m / 2).abs() < m * 0.41 && (b / hucre - x0 - m / 2).abs() < m * 0.41;

  /// Noktanın yüksekliği; pencere dışındaysa 0.
  double yukseklik(double e, double b) {
    final s = (e / hucre - s0) / 2 - 0.25, x = (b / hucre - x0) / 2 - 0.25;
    final i = s.floor(), j = x.floor();
    if (i < 0 || j < 0 || i >= n - 1 || j >= n - 1) return 0;
    final fs = s - i, fx = x - j, o = i * n + j;
    return (rakim[o] * (1 - fx) + rakim[o + 1] * fx) * (1 - fs) + (rakim[o + n] * (1 - fx) + rakim[o + n + 1] * fx) * fs;
  }
}

/// Yazı çevresindeki koyu hat; bulanık gölge her karede ekran kartını yorar.
const ucHale = [
  Shadow(color: Color(0xB00B1F3A), offset: Offset(0.9, 0.9)),
  Shadow(color: Color(0xB00B1F3A), offset: Offset(-0.9, 0.9)),
  Shadow(color: Color(0xB00B1F3A), offset: Offset(0.9, -0.9)),
  Shadow(color: Color(0xB00B1F3A), offset: Offset(-0.9, -0.9)),
];

const _lacivert = Color(0xFF0B1F3A), _altin = Color(0xFFE9B94E), _sis = Color(0xFFD6E0EA);

/// Yer noktasını ekrana taşır.
class UcIzdusum {
  UcIzdusum(this.b, Size s)
      : mx = s.width / 2,
        my = s.height * 0.56;
  final UcBakis b;
  final double mx, my;
  static const odak = 760.0;
  late final sy = math.sin(b.yon), cy = math.cos(b.yon), se = math.sin(b.egim), ce = math.cos(b.egim);
  late final uzak = odak * b.olcek;

  /// [h]: bakılan noktanın yüksekliğine göre, metre.
  Offset yer(double enlem, double boylam, double h) {
    final d = (boylam - b.boylam) * b.mx, k = (enlem - b.enlem) * UcBakis.my, z = h * b.abarti;
    final sag = d * cy - k * sy, ileri = d * sy + k * cy;
    final der = math.max(uzak + ileri * ce - z * se, uzak * 0.14);
    return Offset(mx + sag * odak / der, my - (z * ce + ileri * se) * odak / der);
  }

  /// Ekrandaki noktanın yaklaşık enlem ve boylamı (düz zemin sayılır).
  (double, double) zemin(Offset p) {
    final x = p.dx - mx, y = my - p.dy;
    final ileri = (y * odak / math.max(odak * se - y * ce, 60)) * b.olcek;
    final sag = x * (uzak + ileri * ce) / odak;
    return (b.enlem + (ileri * cy - sag * sy) / UcBakis.my, b.boylam + (sag * cy + ileri * sy) / b.mx);
  }
}

/// Portföydeki mülkler; ekranda üst üste binenler tek işarette toplanır.
class UcKume {
  UcKume(this.yer, this.mulkler);

  /// İşaretin ortası ve yerdeki ucu.
  final Offset yer;
  final List<Mulk> mulkler;
  static const boy = 34.0, capi = 14.0;
  Offset get bas => yer.translate(0, -boy);

  static List<UcKume> topla(List<Mulk> m, UcAlan a, UcBakis b, double taban, Size s) {
    final iz = UcIzdusum(b, s);
    final out = <UcKume>[];
    for (final x in m) {
      final (e, bo) = (x.enlem, x.boylam);
      if (e == null || bo == null) continue;
      final p = iz.yer(e, bo, a.yukseklik(e, bo) - taban);
      if (p.dx < 0 || p.dx > s.width || p.dy < boy || p.dy > s.height + 10) continue;
      final k = out.where((k) => (k.yer - p).distance < capi * 2).firstOrNull;
      k == null ? out.add(UcKume(p, [x])) : k.mulkler.add(x);
    }
    return out;
  }
}

class UcCizer extends CustomPainter {
  UcCizer(this.a, this.b, this.adlar, {required this.taban, this.isaret, this.secili, this.kumeler = const [], this.altlar = const [], this.hafif = false, this.sagdanSola = false});
  final UcAlan a;
  final UcBakis b;
  final List<UcAd> adlar;

  /// Bakılan noktanın (yumuşatılmış) yüksekliği.
  final double taban;

  /// Karnede seçilen nokta.
  final (double, double)? isaret;
  final bool sagdanSola;

  /// Aramada bulunan yer; adı her zaman yazılır.
  final UcAd? secili;
  final List<UcKume> kumeler;

  /// Altta görünen daha kaba pencereler, inceden kabaya.
  final List<UcAlan> altlar;

  /// Telefon yetişemiyorsa hareket sürerken uzaktaki binalar ve bazı adlar çizilmez.
  final bool hafif;

  bool _gorunur(UcAd y) => a.icinde(y) || altlar.any((x) => x.icinde(y));

  static const n = UcAlan.n;
  static final _siralar = <int, Uint16List>{};
  static final _pozlar = {1: Float32List(n * n * 2), 2: Float32List((n ~/ 2 + 1) * (n ~/ 2 + 1) * 2)};

  /// Köşelerin resimdeki yeri (hücre ortası). Anahtar: ağın kaçta bir köşesi kullanılır.
  static final _dokular = {for (final a in const [1, 2]) a: _dokuYap(a)};
  static Float32List _dokuYap(int adim) {
    final g = (n - 1) ~/ adim + 1, o = Float32List(g * g * 2);
    for (var i = 0; i < g * g; i++) {
      o[2 * i] = (i % g) * 8.0 * adim + 2;
      o[2 * i + 1] = (i ~/ g) * 8.0 * adim + 2;
    }
    return o;
  }

  static final _birim = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  static final _yazilar = <String, TextPainter>{};

  /// Uzaktan yakına üçgen sırası; bakış yönüne göre sekiz düzen vardır.
  static Uint16List _sira(int adim, bool satirOnce, bool sTers, bool xTers) =>
      _siralar.putIfAbsent(adim * 8 + (satirOnce ? 4 : 0) | (sTers ? 2 : 0) | (xTers ? 1 : 0), () {
        final n = (UcAlan.n - 1) ~/ adim + 1;
        final o = Uint16List((n - 1) * (n - 1) * 6);
        var k = 0;
        for (var p = 0; p < n - 1; p++) {
          for (var q = 0; q < n - 1; q++) {
            final s0 = satirOnce ? p : q, x0 = satirOnce ? q : p;
            final i = (sTers ? n - 2 - s0 : s0) * n + (xTers ? n - 2 - x0 : x0);
            o[k++] = i;
            o[k++] = i + 1;
            o[k++] = i + n;
            o[k++] = i + 1;
            o[k++] = i + n + 1;
            o[k++] = i + n;
          }
        }
        return o;
      });

  static TextPainter _yazi(String s, double boy, String aile, {Color renk = Colors.white}) =>
      _yazilar.putIfAbsent('$boy$aile${renk.toARGB32()}$s', () {
        if (_yazilar.length > 400) _yazilar.clear();
        return TextPainter(
            text: TextSpan(text: s, style: TextStyle(color: renk, fontSize: boy, fontWeight: FontWeight.w700, fontFamily: aile)),
            textDirection: TextDirection.ltr,
            maxLines: 1)
          ..layout();
      });

  @override
  void paint(Canvas canvas, Size size) {
    const odak = UcIzdusum.odak;
    final mx = size.width / 2, my = size.height * 0.56;

    // Ufuk, gökyüzü ve sis
    final ufuk = my - odak * math.tan(math.min(b.egim, 1.45));
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
              Offset(0, ufuk - 260), Offset(0, my + 40), const [Color(0xFF6F9CC9), _sis, _sis, Color(0xFF17456F)],
              [0, (260 / (my + 300 - ufuk)).clamp(0.0, 0.7), (330 / (my + 300 - ufuk)).clamp(0.0, 0.85), 1]));

    final iz = UcIzdusum(b, size);
    Offset nokta(double e, double bo) {
      for (final x in altlar) {
        if (a.kapsar(e, bo)) break;
        if (x.kapsar(e, bo)) return iz.yer(e, bo, x.yukseklik(e, bo) - taban);
      }
      return iz.yer(e, bo, a.yukseklik(e, bo) - taban);
    }

    for (final x in altlar.reversed) {
      _ag(canvas, iz, x, 2);
    }
    _ag(canvas, iz, a, 1);
    if (a.yapilar case final y? when b.olcek < 5.5) _yapilar(canvas, size, iz, y);

    if (isaret case (final e, final bo)) {
      final p = nokta(e, bo);
      canvas.drawLine(p, p.translate(0, -34), Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5);
      canvas.drawCircle(p.translate(0, -36), 10, Paint()..color = Colors.white);
      canvas.drawCircle(p.translate(0, -36), 7, Paint()..color = const Color(0xFFDC2626));
    }
    for (final k in kumeler) {
      canvas.drawLine(k.yer, k.bas, Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5);
      canvas.drawCircle(k.bas, UcKume.capi, Paint()..color = Colors.white);
      canvas.drawCircle(k.bas, UcKume.capi - 2,
          Paint()..color = k.mulkler.every((m) => m.kapandi) ? const Color(0xFF6B7280) : const Color(0xFF15803D));
      final t = k.mulkler.length == 1
          ? _yazi(String.fromCharCode(Icons.home_rounded.codePoint), 17, Icons.home_rounded.fontFamily!)
          : _yazi('${k.mulkler.length}', 13, Yazi.sans);
      t.paint(canvas, k.bas - Offset(t.width / 2, t.height / 2));
    }

    // Yer adları: önemli olan önce, üst üste binen yazılmaz.
    final sinir = b.olcek > 1900 ? 0 : b.olcek > 650 ? 1 : b.olcek > 330 ? 2 : b.olcek > 62 ? 3 : 4;
    final dolu = <Rect>[
      // Düğmelerin altına ad yazılmaz.
      Rect.fromLTWH(sagdanSola ? 0 : size.width - 60, 0, 60, 112),
      if (b.olcek < 130) Rect.fromLTWH(0, 0, size.width, 52),
      if (isaret case (final e, final bo))
        () {
          final p = nokta(e, bo);
          return Rect.fromLTRB(p.dx - 14, p.dy - 48, p.dx + 14, p.dy + 4);
        }(),
      for (final k in kumeler) Rect.fromCircle(center: k.bas, radius: UcKume.capi + 1),
    ];
    final yaz = <(double, double, double, UcAd)>[];
    for (final (sira, y) in [if (secili case final x?) x, for (final x in adlar) if (x.tur == null) x].indexed) {
      final secik = secili != null && sira == 0;
      if (!secik && secili?.ad == y.ad) continue;
      if (!secik && (y.basamak > sinir || !_gorunur(y))) continue;
      final Offset(dx: px, dy: py) = nokta(y.enlem, y.boylam);
      if (px < 4 || px > size.width - 4 || py < 40 || py > size.height - 6) continue;
      // Köylerde ortaya yakın olan, ötekilerde kalabalık olan önce.
      yaz.add((
        px,
        py,
        secik ? -1 : (y.basamak < 4 ? sira.toDouble() : 1e6 + (px - mx).abs() + (py - my).abs()),
        y,
      ));
    }
    yaz.sort((p, q) => p.$3.compareTo(q.$3));
    var adet = 0;
    for (final (px, py, sira, y) in yaz) {
      if (adet >= 26) break;
      final secik = sira < 0, buyuk = secik || y.basamak <= 1;
      final t = _yazi(y.ad, buyuk ? 12.5 : 11, Yazi.sans, renk: secik ? _lacivert : Colors.white);
      // Yer doluysa çubuk uzatılır, yine olmazsa ad yazılmaz.
      Rect? kutu, dolacak;
      for (final boy in buyuk ? const [26.0, 52.0, 78.0] : const [20.0]) {
        final en = t.width + 14;
        final k = Rect.fromCenter(
            center: Offset(px.clamp(en / 2 + 4, math.max(en / 2 + 4, size.width - en / 2 - 4)), py - boy - t.height / 2),
            width: en,
            height: t.height + 7);
        final alan = Rect.fromLTRB(k.left - 3, k.top - 2, k.right + 3, k.bottom + 2);
        final cubuk = Rect.fromLTRB(px - 3, k.bottom, px + 3, py + 3);
        if (k.top < 0 || dolu.any((d) => d.overlaps(alan) || d.overlaps(cubuk))) continue;
        (kutu, dolacak) = (k, cubuk);
        dolu.add(alan);
        break;
      }
      if (kutu == null) continue;
      final k = kutu;
      dolu.add(dolacak!);
      adet++;
      canvas.drawLine(Offset(px, py), Offset(px, k.bottom), Paint()
        ..color = Colors.white
        ..strokeWidth = 1.4);
      canvas.drawCircle(Offset(px, py), 3, Paint()..color = _altin);
      canvas.drawRRect(RRect.fromRectAndRadius(k, const Radius.circular(7)), Paint()..color = secik ? _altin : _lacivert);
      t.paint(canvas, Offset(k.left + 7, k.top + 3.5));
    }
    _dogal(canvas, size, nokta, dolu);
  }

  /// Dağ, göl, akarsu ve ada adları; simgeli yapılar ve mekânlar. Yerleşimlerden kalan boşluğa yazılır.
  void _dogal(Canvas canvas, Size size, Offset Function(double, double) nokta, List<Rect> dolu) {
    const golge = ucHale;
    TextPainter hale(String t, double boy, Color renk, {bool yatik = false}) => _yazilar.putIfAbsent('h$boy${renk.toARGB32()}$t', () {
          if (_yazilar.length > 400) _yazilar.clear();
          return TextPainter(
              text: TextSpan(
                  text: t,
                  style: TextStyle(
                      color: renk,
                      fontSize: boy,
                      fontWeight: FontWeight.w700,
                      fontStyle: yatik ? FontStyle.italic : null,
                      fontFamily: Yazi.sans,
                      shadows: golge)),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              ellipsis: '…',
              maxLines: 2)
            ..layout(maxWidth: 110);
        });
    final aday = <(double, Offset, UcAd)>[];
    final orta = Offset(size.width / 2, size.height * 0.56);
    for (final y in adlar) {
      if (y.tur == null || b.olcek > y.esik) continue;
      // Arazisi çizilmeyen uzaktaki ad gökte asılı kalmasın.
      if (!_gorunur(y)) continue;
      final p = nokta(y.enlem, y.boylam);
      if (p.dx < 14 || p.dx > size.width - 14 || p.dy < 14 || p.dy > size.height - 14) continue;
      aday.add((y.basamak * 1e7 - math.min(y.esik, 5000) * 1e3 + (p - orta).distance, p, y));
    }
    aday.sort((x, y) => x.$1.compareTo(y.$1));
    var adet = 0;
    for (final (_, p, y) in aday) {
      if (adet >= (hafif ? 22 : 46)) break;
      final simge = _simgeler[y.tur];
      final TextPainter t;
      final Offset ust; // yazının sol üst köşesi
      if (simge != null) {
        t = hale(y.ad, 10.5, Colors.white);
        ust = Offset(p.dx - t.width / 2, p.dy + 10);
      } else if (y.tur == 'dag') {
        t = hale('▲ ${y.ad}', 10.5, const Color(0xFFFFE9CF));
        ust = Offset(p.dx - t.width / 2, p.dy - t.height);
      } else {
        t = hale(y.ad, y.esik > 500 ? 12.5 : 11, y.tur == 'ada' ? const Color(0xFFF5EFD9) : const Color(0xFFBFE6FF), yatik: y.tur != 'ada');
        ust = Offset(p.dx - t.width / 2, p.dy - t.height / 2);
      }
      final yazi = ust & Size(t.width, t.height);
      if (yazi.left < 2 || yazi.right > size.width - 2 || yazi.bottom > size.height - 2) continue;
      if (simge case (final ikon, final renk)) {
        final nk = Rect.fromCircle(center: p, radius: 10);
        if (dolu.any(nk.overlaps)) continue;
        dolu.add(nk);
        canvas.drawCircle(p, 9.5, Paint()..color = Colors.white);
        canvas.drawCircle(p, 8.3, Paint()..color = renk);
        final i = _yazi(String.fromCharCode(ikon.codePoint), 11, ikon.fontFamily!);
        i.paint(canvas, p - Offset(i.width / 2, i.height / 2));
        adet++;
      }
      if (dolu.any(yazi.overlaps)) continue;
      dolu.add(yazi);
      if (simge == null) adet++;
      t.paint(canvas, ust);
    }
  }

  static const _enCokYapi = 4500;
  static final _yp = Float32List(_enCokYapi * 36), _yr = Int32List(_enCokYapi * 18);
  static const _cati = [0xC67F5E, 0xE4D6C3, 0xC4CAD1], _duvar = [0xF3E6D4, 0xEFE4D6, 0xDDE0E3];

  /// Binalar: çatı ve bize bakan duvarlar, uzaktan yakına. Çok sıkışık yerde yakındakiler çizilir.
  void _yapilar(Canvas canvas, Size size, UcIzdusum iz, UcYapilar y) {
    final v = y.veri, n = y.adet, ab = b.abarti;
    final kx = (y.bati - b.boylam) * b.mx, ky = (y.guney - b.enlem) * UcBakis.my;
    final sy = iz.sy, cy = iz.cy, se = iz.se, ce = iz.ce, uzak = iz.uzak;
    const odak = UcIzdusum.odak;
    final secilen = <int>[];
    final derinlik = Float32List(n), kova = Int32List(256);
    int uzaklik(double ileri) => ((ileri / uzak + 1) * 64).floor().clamp(0, 255);
    for (var i = 0; i < n; i++) {
      final o = i * UcYapilar.boy;
      final d = kx + v[o], k = ky + v[o + 1];
      final ileri = d * sy + k * cy, z = (v[o + 6] - taban) * ab;
      final der = uzak + ileri * ce - z * se;
      if (der < uzak * 0.2) continue;
      final px = iz.mx + (d * cy - k * sy) * odak / der, py = iz.my - (z * ce + ileri * se) * odak / der;
      if (px < -60 || px > size.width + 60 || py < -20 || py > size.height + 120) continue;
      derinlik[i] = ileri;
      secilen.add(i);
      kova[uzaklik(ileri)]++;
    }
    var son = 255;
    for (var i = 0, t = 0; i < 256; i++) {
      t += kova[i];
      if (t > (hafif ? _enCokYapi ~/ 2 : _enCokYapi)) {
        son = i - 1;
        break;
      }
    }
    if (son < 255) secilen.removeWhere((i) => uzaklik(derinlik[i]) > son);
    secilen.sort((p, q) => derinlik[q].compareTo(derinlik[p]));
    // Kameranın yerdeki izdüşümü
    final kd = -uzak * ce * sy, kk = -uzak * ce * cy;
    final ex = Float64List(8), ey = Float64List(8);
    var t = 0, r = 0;
    void ucgen(int p, int q, int w, int c1, int c2, int c3) {
      _yp[t++] = ex[p];
      _yp[t++] = ey[p];
      _yp[t++] = ex[q];
      _yp[t++] = ey[q];
      _yp[t++] = ex[w];
      _yp[t++] = ey[w];
      _yr[r++] = c1;
      _yr[r++] = c2;
      _yr[r++] = c3;
    }

    int isikli(int renk, double k) {
      int c(int kay) => (((renk >> kay) & 255) * k).round().clamp(0, 255) << kay;
      return 0xFF000000 | c(16) | c(8) | c(0);
    }

    for (final i in secilen) {
      if (r + 18 > _yr.length) break;
      final o = i * UcYapilar.boy;
      final d = kx + v[o], k = ky + v[o + 1];
      final ux = v[o + 2], uy = v[o + 3], wx = v[o + 4], wy = v[o + 5];
      final z0 = (v[o + 6] - taban) * ab - 2, z1 = z0 + 2 + v[o + 7];
      final tur = v[o + 8].floor(), ton = 0.93 + (v[o + 8] - tur) * 0.3;
      // Köşeler: 0 (-u,-w), 1 (+u,-w), 2 (+u,+w), 3 (-u,+w); 4-7 çatı
      for (var c = 0; c < 4; c++) {
        final a = c == 0 || c == 3 ? -1.0 : 1.0, e = c < 2 ? -1.0 : 1.0;
        final dd = d + a * ux + e * wx, k2 = k + a * uy + e * wy;
        final sag = dd * cy - k2 * sy, ileri = dd * sy + k2 * cy;
        for (var u = 0; u < 2; u++) {
          final z = u == 0 ? z0 : z1;
          final or = odak / math.max(uzak + ileri * ce - z * se, uzak * 0.14);
          ex[c + 4 * u] = iz.mx + sag * or;
          ey[c + 4 * u] = iz.my - (z * ce + ileri * se) * or;
        }
      }
      for (var c = 0; c < 4; c++) {
        // Duvarın dışa bakan yönü: 0-1 arası -w, 1-2 arası +u, 2-3 arası +w, 3-0 arası -u
        final nx = c == 0 ? -wx : c == 1 ? ux : c == 2 ? wx : -ux, ny = c == 0 ? -wy : c == 1 ? uy : c == 2 ? wy : -uy;
        if (nx * (kd - d - nx) + ny * (kk - k - ny) <= 0) continue;
        final boyu = math.sqrt(nx * nx + ny * ny);
        final isik = 0.80 + (boyu < 0.01 ? 0 : 0.20 * (-0.6 * nx + 0.8 * ny) / boyu);
        final ust = isikli(_duvar[tur], isik * ton), alt = isikli(_duvar[tur], isik * ton * 0.74);
        final q = (c + 1) & 3;
        ucgen(c, q, q + 4, alt, alt, ust);
        ucgen(c, q + 4, c + 4, alt, ust, ust);
      }
      final cati = isikli(_cati[tur], ton);
      ucgen(4, 5, 6, cati, cati, cati);
      ucgen(4, 6, 7, cati, cati, cati);
    }
    if (r == 0) return;
    canvas.drawVertices(
        ui.Vertices.raw(VertexMode.triangles, Float32List.sublistView(_yp, 0, t), colors: Int32List.sublistView(_yr, 0, r)),
        BlendMode.dst,
        Paint());
  }

  /// Araziyi uzaktan yakına çizer.
  void _ag(Canvas canvas, UcIzdusum iz, UcAlan x, int adim) {
    final Offset(dx: mx, dy: my) = Offset(iz.mx, iz.my);
    final sy = iz.sy, cy = iz.cy, se = iz.se, ce = iz.ce, uzak = iz.uzak, ab = b.abarti;
    const odak = UcIzdusum.odak;
    final h = x.hucre, adx = 2 * h * b.mx, ady = 2 * h * UcBakis.my;
    final d0 = ((x.x0 + 0.5) * h - b.boylam) * b.mx, k0 = ((x.s0 + 0.5) * h - b.enlem) * UcBakis.my;
    final poz = _pozlar[adim]!, r = x.rakim;
    var i = 0;
    for (var s = 0; s < n; s += adim) {
      final k = k0 + s * ady, ksy = k * sy, kcy = k * cy;
      for (var q = 0; q < n; q += adim, i++) {
        final d = d0 + q * adx, z = (r[s * n + q] - taban) * ab;
        final ileri = d * sy + kcy;
        var der = uzak + ileri * ce - z * se;
        if (der < uzak * 0.14) der = uzak * 0.14;
        final o = odak / der;
        poz[2 * i] = mx + (d * cy - ksy) * o;
        poz[2 * i + 1] = my - (z * ce + ileri * se) * o;
      }
    }
    canvas.drawVertices(
        ui.Vertices.raw(VertexMode.triangles, poz,
            textureCoordinates: _dokular[adim], indices: _sira(adim, cy.abs() >= sy.abs(), cy > 0, sy > 0)),
        BlendMode.srcOver,
        Paint()
          ..shader = ImageShader(x.resim, TileMode.clamp, TileMode.clamp, _birim, filterQuality: FilterQuality.medium));
  }

  @override
  bool shouldRepaint(UcCizer e) => e.b != b || e.a != a || e.taban != taban || e.adlar != adlar || e.secili != secili || e.kumeler != kumeler || e.altlar != altlar || e.hafif != hafif;
}

/// Gezilebilen 3D Türkiye. Nokta verilirse oraya iner, verilmezse bütün ülkeyi gösterir.
class TurkiyeUcEkrani extends StatefulWidget {
  const TurkiyeUcEkrani(
      {super.key, this.enlem, this.boylam, this.yer, this.veri, this.fare = false, this.onMulk, this.onNokta, this.nokta, this.eylemler = const []});
  final double? enlem, boylam;
  final String? yer;
  final UcVeri? veri;

  /// Bilgisayar: tekerlek yaklaştırır, sağ tuş çevirir, oklar gezdirir.
  final bool fare;

  /// Verilirse mülke tıklanınca mülk sayfası yerine bu çağrılır.
  final ValueChanged<Mulk>? onMulk;

  /// Verilirse boş yere tıklanınca oranın enlem ve boylamıyla çağrılır.
  final void Function(double enlem, double boylam)? onNokta;

  /// Seçili nokta: işareti konur, oraya uçulmaz.
  final (double, double)? nokta;

  /// Başlıktaki ek düğmeler.
  final List<Widget> eylemler;

  @override
  State<TurkiyeUcEkrani> createState() => _TurkiyeUcEkraniState();
}

class _TurkiyeUcEkraniState extends State<TurkiyeUcEkrani> with TickerProviderStateMixin {
  late final UcVeri _veri = widget.veri ?? UcVeri.genel;
  double _en = 1; // görünümün genişliği
  Size _boy = Size.zero;
  UcBakis? _b;
  UcAlan? _alan, _ulke; // _alan: en üstte çizilen

  /// Hazır pencereler, en son kullanılan sonda. Her biri 15 MB resim tutar.
  final _hazir = <UcAlan>[];
  static const _enCokHazir = 5;

  /// [_alan]ın altında çizilenler, inceden kabaya.
  List<UcAlan> _altlar = const [];
  List<UcAd> _adlar = const [];
  double _taban = 0;
  bool _hata = false;
  int _kat = 0; // 0: arazi; 2 ya da 5: o kattan deniz manzarası
  KatBolgesi? _bolge;
  bool _katAcik = false;
  double _ilkOlcek = 1, _sonDonus = 0;

  // Uzak yere uçarken yükselinir.
  double _yay = 0;
  bool _arama = false;
  final _yazi = TextEditingController();
  IlceVeri? _ilceler;
  List<UcYer> _yerler = const [];
  UcAd? _secili;

  UcBakis _nereden = const UcBakis(39, 35, 4000, 0, 1), _nereye = const UcBakis(39, 35, 4000, 0, 1);
  late final AnimationController _ucus = AnimationController(vsync: this)
    ..addListener(() {
      final t = Curves.easeInOutCubic.transform(_ucus.value);
      double ara(double p, double q) => p + (q - p) * t;
      // Ölçek katlanarak değişir; yer değişimi de ona uyar ki yakınken savrulmasın.
      final o = _nereden.olcek * math.pow(_nereye.olcek / _nereden.olcek, t);
      final yay = 1 + _yay * math.sin(math.pi * t);
      final y = (_nereden.olcek - _nereye.olcek).abs() < 1e-6 ? t : (_nereden.olcek - o) / (_nereden.olcek - _nereye.olcek);
      _git(UcBakis(_nereden.enlem + (_nereye.enlem - _nereden.enlem) * y, _nereden.boylam + (_nereye.boylam - _nereden.boylam) * y,
          o * yay, ara(_nereden.yon, _nereye.yon), ara(_nereden.egim, _nereye.egim)));
    });

  double get _enUzak => 1690000 / _en;
  UcBakis get _butun => UcBakis(38.9, 35.2, _enUzak, 0, 0.95);

  // Parmak kalkınca harita aynı hızla kayar ve yavaşça durur.
  late final Ticker _kayma = createTicker(_kay);
  Duration _kaymaAni = Duration.zero;
  Offset _hiz = Offset.zero; // piksel/sn
  double _zoomHizi = 0; // ln(ölçek)/sn
  bool _parmak = false;
  final _saat = Stopwatch()..start();
  int _sonCimdik = -10000, _sonKare = 0;
  static const _surtunme = 3.4;

  bool get _hareketli => _parmak || _kayma.isActive || _ucus.isAnimating;

  void _kay(Duration t) {
    final dt = ((t - _kaymaAni).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _kaymaAni = t;
    final v = _b!;
    final f = _hiz * dt, z = _zoomHizi * dt;
    final yavas = math.exp(-_surtunme * dt);
    _hiz *= yavas;
    _zoomHizi *= yavas;
    var y = _suruklenen(UcBakis(v.enlem, v.boylam, (v.olcek * math.exp(z)).clamp(0.7, _enUzak * 1.3), v.yon, v.egim), f);
    if (_capa case final c?) {
      // Farenin altındaki yer, yaklaşırken farenin altında kalır.
      final (e0, b0) = UcIzdusum(v, _boy).zemin(c);
      final (e1, b1) = UcIzdusum(y, _boy).zemin(c);
      y = UcBakis(y.enlem + e0 - e1, y.boylam + b0 - b1, y.olcek, y.yon, y.egim);
    }
    _git(y);
    if (_hiz.distance < 14 && _zoomHizi.abs() < 0.04) {
      _kayma.stop();
      _hiz = Offset.zero;
      _zoomHizi = 0;
      _capa = null;
      _durdu();
    }
  }

  /// Parmak haritayı tutup [f] kadar sürükler.
  static UcBakis _suruklenen(UcBakis v, Offset f) {
    final sag = -f.dx * v.olcek, ileri = f.dy * v.olcek / math.sin(v.egim);
    final cy = math.cos(v.yon), sy = math.sin(v.yon);
    return UcBakis(
        v.enlem + (ileri * cy - sag * sy) / UcBakis.my, v.boylam + (sag * cy + ileri * sy) / v.mx, v.olcek, v.yon, v.egim);
  }

  /// Tekerlekle yaklaşırken farenin yeri.
  Offset? _capa;

  /// Hızı [_kay] yavaşlatır: toplam yol = hız / sürtünme.
  void _it({double zoom = 0, Offset kay = Offset.zero, Offset? capa}) {
    _ucus.stop();
    _capa = capa;
    _zoomHizi = (_zoomHizi + zoom * _surtunme).clamp(-9.0, 9.0);
    _hiz = capa != null ? Offset.zero : _hiz + kay * _surtunme;
    if (_hiz.distance > 3000) _hiz = _hiz * (3000 / _hiz.distance);
    if (_kayma.isActive) return;
    _kaymaAni = Duration.zero;
    _kayma.start();
  }

  void _tekerlek(PointerSignalEvent o) {
    if (o is! PointerScrollEvent || _b == null || _arama) return;
    // Haritanın üstündeyken arkadaki sayfa kaymasın.
    GestureBinding.instance.pointerSignalResolver
        .register(o, (_) => _it(zoom: (o.scrollDelta.dy / 100).clamp(-3.0, 3.0) * 0.32, capa: o.localPosition));
  }

  void _sagTus(PointerMoveEvent o) {
    final v = _b;
    if (v == null || o.buttons & kSecondaryButton == 0) return;
    _git(UcBakis(v.enlem, v.boylam, v.olcek, v.yon - o.delta.dx * 0.005, v.egim + o.delta.dy * 0.004));
  }

  KeyEventResult _tus(FocusNode _, KeyEvent o) {
    if (o is KeyUpEvent || _b == null || _arama) return KeyEventResult.ignored;
    const adim = 90.0;
    final t = o.logicalKey;
    if (t == LogicalKeyboardKey.escape && widget.eylemler.isEmpty && Navigator.canPop(context)) {
      Navigator.pop(context);
      return KeyEventResult.handled;
    }
    final (zoom, kay) = switch (t) {
      LogicalKeyboardKey.arrowLeft => (0.0, const Offset(adim, 0)),
      LogicalKeyboardKey.arrowRight => (0.0, const Offset(-adim, 0)),
      LogicalKeyboardKey.arrowUp => (0.0, const Offset(0, adim)),
      LogicalKeyboardKey.arrowDown => (0.0, const Offset(0, -adim)),
      LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd || LogicalKeyboardKey.equal => (-0.45, Offset.zero),
      LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract => (0.45, Offset.zero),
      _ => (0.0, Offset.zero),
    };
    if (zoom == 0 && kay == Offset.zero) return KeyEventResult.ignored;
    _it(zoom: zoom, kay: kay);
    return KeyEventResult.handled;
  }

  final _odak = FocusNode(debugLabel: 'uc-harita');

  /// Sağ tuş çevirirken harita ayrıca sürüklenmez.
  bool _sag = false;

  void _parmakBasla(ScaleStartDetails d) {
    if (_sag) return;
    _capa = null;
    _ucus.stop();
    _kayma.stop();
    _hiz = Offset.zero;
    // Çimdikten sonra parmaklar aynı anda kalkmaz; tek parmak kalınca hız unutulmasın.
    if (d.pointerCount > 1 || _saat.elapsedMilliseconds - _sonCimdik > 150) _zoomHizi = 0;
    _parmak = true;
    _ilkOlcek = _b!.olcek;
    _sonDonus = 0;
    _sonKare = _saat.elapsedMilliseconds;
  }

  void _parmakGit(ScaleUpdateDetails d) {
    if (_sag) return;
    final v = _b!, f = d.focalPointDelta;
    final an = _saat.elapsedMilliseconds, dt = math.max(1, an - _sonKare) / 1000;
    _sonKare = an;
    if (d.pointerCount < 2) {
      _hiz = _hiz * 0.6 + f / dt * 0.4;
      _git(_suruklenen(v, f));
      return;
    }
    final don = d.rotation - _sonDonus;
    _sonDonus = d.rotation;
    final o = _ilkOlcek / d.scale;
    _zoomHizi = _zoomHizi * 0.6 + math.log(o / v.olcek) / dt * 0.4;
    _sonCimdik = an;
    _git(UcBakis(v.enlem, v.boylam, o, v.yon - don, v.egim + f.dy * 0.005));
  }

  void _parmakBitti(ScaleEndDetails d) {
    if (_sag) return _durdu();
    final an = _saat.elapsedMilliseconds, cimdik = an - _sonCimdik < 150;
    if (d.pointerCount > 0) return; // öteki parmak hâlâ basılı
    _parmak = false;
    final h = d.velocity.pixelsPerSecond;
    _hiz = cimdik || h.distance < 80 ? Offset.zero : h * math.min(1, 4000 / h.distance);
    _zoomHizi = cimdik ? _zoomHizi.clamp(-5.0, 5.0) : 0;
    if (_hiz == Offset.zero && _zoomHizi.abs() < 0.3) {
      _zoomHizi = 0;
      _durdu();
      return;
    }
    _kaymaAni = Duration.zero;
    _kayma.start();
  }

  /// Hareket bitince eksik kalanlar çizilir, pencere bakılan yere göre tazelenir.
  void _durdu() {
    if (!mounted) return;
    setState(() => _hafif = false);
    _yenile();
  }

  /// Hareket sırasında kareler gecikiyorsa çizim sadeleşir; yetişen telefonda hiçbir şey eksilmez.
  bool _hafif = false;
  double _kareSuresi = 0;
  void _kareler(List<ui.FrameTiming> l) {
    if (!_hareketli) return;
    for (final t in l) {
      _kareSuresi += (math.max(t.buildDuration.inMicroseconds, t.rasterDuration.inMicroseconds) / 1000 - _kareSuresi) * 0.2;
    }
    if (_kareSuresi > 17) _hafif = true;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_kareler);
    KatBolgesi.yukle().then((v) {
      if (mounted) setState(() => _bolge = v);
    });
    _ucus.addStatusListener((d) {
      if (d == AnimationStatus.completed) _durdu();
    });
  }

  @override
  void didUpdateWidget(TurkiyeUcEkrani eski) {
    super.didUpdateWidget(eski);
    final e = widget.enlem, b = widget.boylam;
    if (_b == null || _alan == null || e == null || b == null || (e == eski.enlem && b == eski.boylam)) return;
    // Listeden başka mülk seçildi.
    _ucAc(UcBakis(e, b, math.min(_b!.olcek, _varis), _b!.yon, 0.66), 2600);
  }

  @override
  void dispose() {
    _odak.dispose();
    WidgetsBinding.instance.removeTimingsCallback(_kareler);
    for (final a in _hazir) {
      a.resim.dispose();
    }
    _ulke?.resim.dispose();
    _kayma.dispose();
    _ucus.dispose();
    _yazi.dispose();
    super.dispose();
  }

  /// Mülkün çevresi, seçilen noktanın sokağı görünecek uzaklık.
  double get _varis => widget.nokta == null ? 34 : 4.5;

  void _basla(double en) {
    _en = en;
    final e = widget.enlem, b = widget.boylam;
    if (e != null && b != null) {
      _b = UcBakis(e, b, 420, -0.5, 1.15);
      _ilkUcus = (UcBakis(e, b, _varis, -0.2, 0.66), 3400);
    } else {
      _b = UcBakis(38.9, 35.2, _enUzak * 1.25, -0.35, 1.35);
      _ilkUcus = (_butun, 2400);
    }
    _yenile();
  }

  /// İlk görüntü gelince başlayacak uçuş; boş ekranda uçulmasın.
  (UcBakis, int)? _ilkUcus;

  void _ucAc(UcBakis hedef, int ms) {
    _kayma.stop();
    _capa = null;
    _hiz = Offset.zero;
    _zoomHizi = 0;
    _nereden = _b!;
    _nereye = hedef;
    final uzaklik = math.sqrt(math.pow((hedef.enlem - _b!.enlem) * UcBakis.my, 2) + math.pow((hedef.boylam - _b!.boylam) * hedef.mx, 2));
    _yay = (uzaklik / (math.max(hedef.olcek, _b!.olcek) * 900) - 0.5).clamp(0.0, 60.0);
    _ucus.duration = Duration(milliseconds: ms);
    _ucus.forward(from: 0);
    _yenile();
  }

  void _git(UcBakis b) {
    setState(() {
      _b = UcBakis(b.enlem.clamp(35.4, 42.4), b.boylam.clamp(25.4, 45.0), b.olcek.clamp(0.7, _enUzak * 1.3), b.yon,
          b.egim.clamp(0.36, 1.5));
      _katDenetle();
      _sec();
      final a = _alan;
      if (a != null) _taban += (a.yukseklik(_b!.enlem, _b!.boylam) - _taban) * 0.18;
    });
    _yenile();
  }

  /// Hazır pencerelerden çizilecekleri seçer: en incesi üstte, ekranı dolduran bulunana kadar altına kabaları.
  void _sec() {
    final b = _b!;
    var aday = [for (final x in _hazir) if (x.kat == _kat && x.icerir(b) && x.piksel(b) >= 0.9) x];
    if (aday.isEmpty) aday = [for (final x in _hazir) if (x.icerir(b) && x.piksel(b) >= 0.9) x];
    double uzak(UcAlan x) => x._uzak(b.enlem, b.boylam);
    aday.sort((x, y) => x.kademe != y.kademe ? x.kademe - y.kademe : uzak(x).compareTo(uzak(y)));
    final sira = <UcAlan>[];
    var dolu = false;
    for (final x in aday) {
      sira.add(x);
      dolu = dolu || x.doldurur(b, _boy);
      if (sira.length == 3 || (dolu && sira.length == 2)) break;
    }
    // Bütün ülke yalnızca boşluk kalacaksa.
    if (_ulke case final u? when !dolu && !sira.contains(u)) {
      if (sira.length == 3) sira.removeLast();
      sira.add(u);
    }
    if (sira.isEmpty) return;
    for (final x in sira) {
      if (_hazir.remove(x)) _hazir.add(x);
    }
    final alt = sira.sublist(1);
    if (!listEquals(alt, _altlar)) _altlar = alt;
    if (_alan != sira.first) {
      final ilk = _alan == null;
      _alan = sira.first;
      if (ilk) _taban = _alan!.yukseklik(b.enlem, b.boylam);
      _adGetir(b);
    }
  }

  int _adSira = 0;

  /// Bakışa göre yazılacak adları getirir; geç gelen eskisi yenisini ezmez.
  Future<void> _adGetir(UcBakis b) async {
    final s = ++_adSira;
    final l = await _veri.adlar(b);
    if (!mounted || s != _adSira) return;
    setState(() => _adlar = [
          for (final y in l)
            if ((_alan?.icinde(y) ?? true) || _altlar.any((x) => (x != _ulke || _en > 900) && x.icinde(y))) y,
        ]);
  }

  /// [b] bakışının [k] kademesi hazırsa ya da hazırlanıyorsa yeniden çizilmez.
  bool _var(UcBakis b, int k, int m, int pay) {
    final (s, c) = UcAlan.kose(b, k);
    bool yakin(int s0, int x0) => math.max((s - s0).abs(), (c - x0).abs()) <= pay;
    return [..._hazir, if (_ulke case final u?) u].any((x) => x.kademe == k && x.kat == m && yakin(x.s0, x.x0)) ||
        _suren.any((x) {
          final (s0, x0) = UcAlan.kose(x.$1, x.$2);
          return x.$2 == k && x.$3 == m && yakin(s0, x0);
        });
  }

  /// Hazırlanan pencereler (bakış, kademe, kat); aynı anda en çok iki.
  final _suren = <(UcBakis, int, int)>[];

  /// Hazırlanacak sıradaki pencere: gidilen yer, sonra dört ve on altı kat genişi (uzaklaşınca hazır olsun), sonra ülke.
  (UcBakis, int, int)? _siradaki() {
    final v = _b!, ilk = _ilkUcus?.$1;
    final UcBakis b;
    if (_ucus.isAnimating) {
      b = _nereye;
    } else {
      // Kayarken yarım saniye sonra varılacak yer ve uzaklık.
      final o = v.olcek * math.exp((_zoomHizi * 0.4).clamp(-0.7, 1.4));
      b = _suruklenen(UcBakis(v.enlem, v.boylam, o.clamp(0.7, _enUzak * 1.3), v.yon, v.egim), _hiz.distance < 1 ? Offset.zero : _hiz * math.min(0.5, 160 / _hiz.distance));
    }
    final k = _alan == null || _ucus.isAnimating ? b.kademe : b.kademeyle(_alan!.kademe), pay = _hareketli ? 64 : 32;
    // Ülke penceresi hep en geniş kademededir: geniş ekranda da iki ucu birden sığar.
    final ulke = (_butun, 6, 0);
    // Geniş ekranın kenarları ince pencereye sığmaz: altına dört kat yerine iki kat kabası konur.
    final (ara, dis) = _en > 900 ? (1, 3) : (2, 4);
    if (k >= 6 && _kat == 0) return _ulke == null && !_suren.contains(ulke) ? ulke : null;
    for (final (x, y, p) in [
      (b, k, pay),
      if (ilk != null) (ilk, ilk.kademe, 0),
      if (k + ara < 6) (b, k + ara, 64),
      if (k + dis < 6) (b, k + dis, 64),
    ]) {
      if (!_var(x, y, _kat, p)) return (x, y, _kat);
    }
    return _ulke == null && !_suren.contains(ulke) ? ulke : null;
  }

  /// Eksik pencereleri hazırlatır; o sırada hazır olanlar çizilir.
  void _yenile() {
    if (_b == null || _saat.elapsedMilliseconds < _bekle) return;
    while (_suren.length < 2) {
      final s = _siradaki();
      if (s == null) return;
      _suren.add(s);
      if (_alan == null) unawaited(_adGetir(s.$1));
      unawaited(_hazirla(s));
    }
  }

  Future<void> _hazirla((UcBakis, int, int) s) async {
    final (b, k, m) = s;
    final a = await UcAlan.getir(_veri, b, kat: m, kademe: k);
    _suren.remove(s);
    if (!mounted) {
      a?.resim.dispose();
      return;
    }
    if (a == null) {
      // İnternet yok: her karede yeniden istenmesin.
      _bekle = _saat.elapsedMilliseconds + 2000;
      setState(() => _hata = _alan == null);
      return;
    }
    setState(() {
      _hata = false;
      if (_ulke == null && k >= 6 && m == 0) {
        _ulke = a;
      } else {
        _hazir.add(a);
      }
      _sec();
      for (var i = 0; _hazir.length > _enCokHazir && i < _hazir.length;) {
        final x = _hazir[i];
        if (x == a || x == _alan || _altlar.contains(x)) {
          i++;
          continue;
        }
        _hazir.removeAt(i);
        WidgetsBinding.instance.addPostFrameCallback((_) => x.resim.dispose());
      }
    });
    if (_ilkUcus case (final h, final ms)? when _alan != null) {
      _ilkUcus = null;
      _ucAc(h, ms);
    } else {
      _yenile();
    }
  }

  int _bekle = 0;

  /// 2 katla sınırlı ilçeye girince 5. katın resmi kalmaz.
  void _katDenetle() {
    if (_kat == 5 && _bolge?.durum(_b!.enlem, _b!.boylam) == KatDurumu.sinirli) _kat = 2;
    // Uzakta manzara düğmeleri gizlidir; renkleri de kalmasın.
    if (_kat > 0 && _b!.olcek > 300) _kat = 0;
  }

  void _katman(int m) {
    setState(() {
      _kat = m;
      _sec();
    });
    _yenile();
  }

  void _aramaAc() {
    setState(() {
      _arama = true;
      _yazi.clear();
    });
    if (_ilceler == null) {
      ilceYukle().then((v) {
        if (mounted) setState(() => _ilceler = v);
      }).catchError((Object e) => Gunluk.yaz('3D ARAMA ilçe: $e'));
    }
    if (_yerler.isEmpty) {
      _veri.yerler().then((v) {
        if (mounted) setState(() => _yerler = v);
      });
    }
  }

  void _yereUc(UcAd y, double olcek) {
    setState(() {
      _arama = false;
      _secili = y;
    });
    final b = _b!;
    _ucAc(UcBakis(y.enlem, y.boylam, olcek.clamp(0.7, _enUzak), b.yon, 0.72), 2600);
  }

  Future<void> _ilceyeUc(YerSonuc y) async {
    // Sınır dikdörtgeninin ortası denize düşebilir; merkezin kendisi bilinirse oraya gidilir.
    final k = trFold(y.ad);
    final adlar = await _veri.adlar(const UcBakis(39, 35, 4000, 0, 1));
    if (!mounted) return;
    final m = adlar
        .where((a) =>
            trFold(a.ad) == k && a.enlem > y.minLat && a.enlem < y.maxLat && a.boylam > y.minLon && a.boylam < y.maxLon)
        .firstOrNull;
    final en = (y.maxLon - y.minLon) * 88000, boy = (y.maxLat - y.minLat) * UcBakis.my;
    _yereUc(UcAd(y.ad, m?.enlem ?? y.merkezLat, m?.boylam ?? y.merkezLon, 0), math.max(en, boy) / _en * (y.ilMi ? 0.9 : 0.7));
  }

  /// Ekranda tıklanan yer; arazinin yüksekliği hesaba katılır.
  (double, double) _tiklanan(Offset p) {
    final iz = UcIzdusum(_b!, _boy), a = _alan!;
    var q = p;
    var y = iz.zemin(q);
    for (var i = 0; i < 12; i++) {
      final fark = p - iz.yer(y.$1, y.$2, a.yukseklik(y.$1, y.$2) - _taban);
      if (fark.distance < 0.5) break;
      q += fark * 0.7;
      y = iz.zemin(q);
    }
    return y;
  }

  void _dokun(Offset p, List<UcKume> kumeler) {
    final k = kumeler.where((k) => (k.bas - p).distance < 26).firstOrNull;
    if (k == null) {
      if (widget.onNokta case final f?) {
        final (e, bo) = _tiklanan(p);
        f(e, bo);
      }
      return;
    }
    final b = _b!;
    // Kalabalık işarette önce yaklaşılır; daha yaklaşılamıyorsa liste açılır.
    if (k.mulkler.length > 1 && b.olcek > 3) {
      final e = k.mulkler.map((m) => m.enlem!).reduce((x, y) => x + y) / k.mulkler.length;
      final bo = k.mulkler.map((m) => m.boylam!).reduce((x, y) => x + y) / k.mulkler.length;
      _ucAc(UcBakis(e, bo, math.max(0.7, b.olcek / 4), b.yon, b.egim), 1200);
      return;
    }
    if (widget.onMulk != null && k.mulkler.length == 1) return widget.onMulk!(k.mulkler.first);
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 8), children: [
          for (final m in k.mulkler)
            ListTile(
              leading: Icon(Icons.home_work_rounded, color: m.kapandi ? const Color(0xFF6B7280) : const Color(0xFF15803D)),
              title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text([m.konum, if (m.fiyat > 0) tl(m.fiyat)].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.pop(c);
                if (widget.onMulk case final f?) return f(m);
                Navigator.push(context, MaterialPageRoute(builder: (_) => MulkDetailScreen(id: m.id!)));
              },
            ),
        ]),
      ),
    );
  }

  Widget _sonuclar() {
    final yazi = _yazi.text.trim();
    final konum = koordinatOku(yazi);
    final ilce = yazi.length < 2 ? const <YerSonuc>[] : _ilceler?.ara(yazi, sinir: 4) ?? const <YerSonuc>[];
    final yer = UcVeri.ara(_yerler, yazi, sinir: 12);
    if (yazi.length < 2) return const SizedBox();
    return Material(
      color: Renk.yuzey,
      child: ListView(padding: EdgeInsets.zero, children: [
        if (konum != null)
          ListTile(
            leading: const Icon(Icons.my_location_rounded, size: 20),
            title: Text('${konum.lat}, ${konum.lon}'),
            subtitle: Text('${L.t('map.enlem')}, ${L.t('map.boylam')}'),
            onTap: () => _yereUc(UcAd('${konum.lat}, ${konum.lon}', konum.lat, konum.lon, 4), 1.8),
          ),
        for (final y in ilce)
          ListTile(
            leading: Icon(y.ilMi ? Icons.location_city : Icons.place_outlined, size: 20),
            title: Text(y.ad),
            subtitle: Text(y.ilMi ? L.t('map.il') : y.il),
            onTap: () => _ilceyeUc(y),
          ),
        for (final y in yer)
          ListTile(
            leading: const Icon(Icons.holiday_village_outlined, size: 20),
            title: Text(y.ad),
            subtitle: Text(y.ust),
            onTap: () => _yereUc(UcAd(y.ad, y.enlem, y.boylam, 4), 16),
          ),
        if (ilce.isEmpty && yer.isEmpty && konum == null)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(L.t('arama.sonuc_yok'), textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mulkler = context.watch<AppState?>()?.mulkler ?? const <Mulk>[];
    Widget secim(String t, int deger) => ChoiceChip(
          label: Text(t),
          selected: _kat == deger,
          onSelected: (_) => _katman(deger),
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          selectedColor: _altin,
          backgroundColor: _lacivert.withValues(alpha: 0.85),
          side: BorderSide.none,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: _kat == deger ? _lacivert : Colors.white),
        );
    Widget dugme(IconData simge, String ipucu, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: IconButton.filled(
            tooltip: ipucu,
            style: IconButton.styleFrom(backgroundColor: _lacivert.withValues(alpha: 0.85), foregroundColor: Colors.white),
            onPressed: f,
            icon: Icon(simge, size: 22),
          ),
        );
    return Scaffold(
      backgroundColor: _lacivert,
      appBar: AppBar(
        backgroundColor: _lacivert,
        foregroundColor: Colors.white,
        title: _arama
            ? TextField(
                controller: _yazi,
                autofocus: true,
                textInputAction: TextInputAction.search,
                cursorColor: _altin,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: InputDecoration(
                    hintText: L.t('uc.ara'),
                    hintStyle: const TextStyle(color: Color(0xFF9DB0CC), fontSize: 15),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false),
                onChanged: (_) => setState(() {}),
              )
            : Text(widget.yer ?? L.t('uc.turkiye'), style: Yazi.baslik.copyWith(color: Colors.white, fontSize: 18)),
        actions: [
          IconButton(
            tooltip: L.t('map.ara'),
            icon: Icon(_arama ? Icons.close_rounded : Icons.search_rounded),
            onPressed: _b == null ? null : () => _arama ? setState(() => _arama = false) : _aramaAc(),
          ),
          ...widget.eylemler,
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Focus(focusNode: _odak, autofocus: widget.fare, onKeyEvent: widget.fare ? _tus : null, child: LayoutBuilder(builder: (context, c) {
              if (_b == null) {
                _en = c.maxWidth;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _b == null) _basla(c.maxWidth);
                });
              }
              _en = c.maxWidth;
              _boy = c.biggest;
              final a = _alan, b = _b;
              if (a == null || b == null) {
                return Center(
                  child: _hata
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(L.t('cevre.hata'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                            TextButton(
                                onPressed: () {
                                  setState(() => _hata = false);
                                  _bekle = 0;
                                  _yenile();
                                },
                                child: Text(L.t('cevre.yenile'), style: const TextStyle(color: _altin))),
                          ]),
                        )
                      : Stack(alignment: Alignment.center, children: [
                          Image.asset('assets/logo/amblem_ikon.png', width: 74),
                          const SizedBox.square(dimension: 116, child: CircularProgressIndicator(color: _altin, strokeWidth: 3)),
                        ]),
                );
              }
              final yakin = b.olcek < 130;
              final durum = _bolge?.durum(b.enlem, b.boylam) ?? KatDurumu.belirsiz;
              final kumeler = UcKume.topla(mulkler, a, b, _taban, c.biggest);
              return Stack(fit: StackFit.expand, children: [
                Listener(
                  onPointerSignal: widget.fare ? _tekerlek : null,
                  onPointerMove: widget.fare ? _sagTus : null,
                  onPointerUp: widget.fare ? (_) => _hareketli ? null : _durdu() : null,
                  onPointerDown: (o) {
                    if (widget.fare) _odak.requestFocus();
                    _sag = widget.fare && o.buttons & kSecondaryButton != 0;
                    if (_sag) _ucus.stop();
                    // Kayan harita dokununca durur.
                    if (!_kayma.isActive) return;
                    _kayma.stop();
                    _hiz = Offset.zero;
                    _zoomHizi = 0;
                    _durdu();
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    trackpadScrollCausesScale: widget.fare,
                    onTapUp: (d) => _dokun(d.localPosition, kumeler),
                    onDoubleTapDown: (d) {
                      final h = UcIzdusum(b, c.biggest).zemin(d.localPosition);
                      _ucAc(UcBakis(h.$1, h.$2, math.max(0.7, b.olcek / 3), b.yon, b.egim), 900);
                    },
                    onDoubleTap: () {},
                    onScaleStart: _parmakBasla,
                    onScaleUpdate: _parmakGit,
                    onScaleEnd: _parmakBitti,
                    child: ClipRect(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: UcCizer(a, b, _adlar,
                            taban: _taban,
                            secili: _secili,
                            kumeler: kumeler,
                            altlar: _altlar,
                            hafif: _hafif,
                            sagdanSola: Directionality.of(context) == TextDirection.rtl,
                            isaret: widget.nokta ?? (widget.enlem == null ? null : (widget.enlem!, widget.boylam!))),
                      ),
                    ),
                  ),
                ),
                if (yakin && (a.denizGorur || _kat > 0))
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 60,
                    child: Wrap(spacing: 8, children: [
                      secim(L.t('karne.arazi'), 0),
                      for (final n in [
                        2,
                        if (durum != KatDurumu.sinirli && (_kat == 5 || _katAcik || durum == KatDurumu.yuksek)) 5,
                      ])
                        secim(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(n)}), n),
                      if (durum == KatDurumu.belirsiz && !_katAcik && _kat != 5)
                        ActionChip(
                          label: Text(L.t('karne.daha_kat')),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _katAcik = true;
                            _katman(5);
                          },
                          backgroundColor: _lacivert.withValues(alpha: 0.85),
                          side: BorderSide.none,
                          labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFB9C9E0)),
                        ),
                    ]),
                  ),
                PositionedDirectional(
                  top: 0,
                  end: 8,
                  child: Column(children: [
                    dugme(Icons.public_rounded, L.t('uc.turkiye'), () => _ucAc(_butun, 1800)),
                    if (b.yon.abs() > 0.05)
                      dugme(Icons.navigation_rounded, L.t('uc.kuzey'),
                          () => _ucAc(UcBakis(b.enlem, b.boylam, b.olcek, 0, b.egim), 500)),
                    if (widget.fare) ...[
                      dugme(Icons.add_rounded, '+', () => _it(zoom: -0.7)),
                      dugme(Icons.remove_rounded, '-', () => _it(zoom: 0.7)),
                    ],
                  ]),
                ),
                PositionedDirectional(
                  start: 8,
                  bottom: _kat > 0 && yakin ? 82 : 8,
                  child: IgnorePointer(
                    child: Text(
                        '${b.enlem.toStringAsFixed(5)}, ${b.boylam.toStringAsFixed(5)}'
                        '${a.yapilar == null || b.olcek >= 5.5 ? '' : '\n${L.t('uc.bina')}'}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            shadows: [Shadow(color: Colors.black87, blurRadius: 3)])),
                  ),
                ),
                if (_kat > 0 && yakin)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration:
                            BoxDecoration(color: _lacivert.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(12)),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Wrap(spacing: 12, runSpacing: 5, alignment: WrapAlignment.center, children: [
                          for (final m in UcResim.manzaraRenkleri.entries)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                  width: 13,
                                  height: 13,
                                  decoration: BoxDecoration(color: m.value, borderRadius: BorderRadius.circular(4))),
                              const SizedBox(width: 5),
                              Text(L.t('karne.manzara_${m.key}'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ]),
                          const SizedBox(height: 4),
                          Text(L.t('uc.manzara_not'),
                              textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFD6E0EA), fontSize: 11, height: 1.3)),
                        ]),
                        ]),
                      ),
                    ),
                  ),
                if (_arama) _sonuclar(),
              ]);
            })),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, yatayTelefon(context) ? 3 : 8, 16, yatayTelefon(context) ? 3 : 8),
            child: Text(yatayTelefon(context) ? '© OpenStreetMap, Copernicus' : '${L.t(widget.fare ? 'uc.gez_fare' : 'uc.gez')}\n${L.t('uc.buyutme')} © OpenStreetMap, Copernicus',
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9DB0CC), fontSize: 11, height: 1.4)),
          ),
        ]),
      ),
    );
  }
}
