import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'gunluk.dart';
import 'ilce_bul.dart';
import 'kfe_yukle.dart' show ilceYukle;
import 'l10n.dart';
import 'matching.dart' show trFold;
import 'models.dart';
import 'screens/portfolio_screen.dart' show MulkDetailScreen;
import 'theme.dart';
import 'widgets.dart';
import 'yer_bilgisi.dart';

/// Türkiye'nin kademeli 3D arazisi (tool/arazi_kademe.py). Kademe 0'da hücre 3 saniye (~90 m), her kademede iki katı.
class UcKare {
  UcKare(this.rakim, this.sinif, this.yapi);
  static const n = 240;
  final Int16List rakim;

  /// 0-72: denizin göründüğü yön sayısı; 253 göl, 254 Türkiye dışı, 255 deniz.
  final Uint8List sinif;
  final Uint8List yapi;

  static final deniz = UcKare(Int16List(n * n), Uint8List(n * n)..fillRange(0, n * n, 255), Uint8List(n * n));

  static UcKare coz(List<int> b) {
    final p = gzip.decode(b);
    const kat = n * n;
    final r = Int16List(kat), s = Uint8List(kat), y = Uint8List(kat);
    for (var i = 0; i < n; i++) {
      var top = 0;
      for (var x = 0; x < n; x++) {
        final o = i * n + x;
        top = (top + (p[o] | (p[kat + o] << 8))) & 0xFFFF;
        r[o] = top;
        s[o] = p[2 * kat + o];
        y[o] = p[3 * kat + o];
      }
    }
    return UcKare(r, s, y);
  }

  /// Üst kademenin dörtte birinden büyütülür: [ds], [dx] hangi çeyrek.
  UcKare ceyrek(int ds, int dx) {
    final r = Int16List(n * n), s = Uint8List(n * n), y = Uint8List(n * n);
    for (var i = 0; i < n; i++) {
      for (var x = 0; x < n; x++) {
        final u = (ds * n ~/ 2 + i ~/ 2) * n + dx * n ~/ 2 + x ~/ 2, o = i * n + x;
        r[o] = rakim[u];
        s[o] = sinif[u];
        y[o] = yapi[u];
      }
    }
    return UcKare(r, s, y);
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
      final (durum, b) = await YerBilgisi.indir('$adres/arazi-veri/tr/p/$k/$y/$x.bin.gz');
      if (b != null) return UcKare.coz(b);
      if (durum != 404) return null;
      if (k >= 2) return UcKare.deniz;
      // Kademe 0 ve 1'de olmayan kare açık deniz ya da komşu ülkedir; hangisi olduğu üst kademede yazar.
      return (await kare(k + 1, y ~/ 2, x ~/ 2))?.ceyrek(y % 2, x % 2);
    } catch (e) {
      Gunluk.yaz('3D KARE $k/$y/$x okunamadı: $e');
      return null;
    }
  }

  List<UcYer>? _yerler;

  /// Bütün köy ve mahalleler (arama için); ulaşılamazsa boş.
  Future<List<UcYer>> yerler() async {
    if (_yerler case final y?) return y;
    try {
      final (_, v) = await YerBilgisi.indir('$adres/arazi-veri/tr/p/ara.json.gz');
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

  List<UcAd>? _buyuk;
  final _koyler = <String, List<UcAd>>{};

  /// İller ve ilçeler; [koy] ise çevredeki köy ve mahalleler de.
  Future<List<UcAd>> adlar(double e, double b, {required bool koy}) async {
    List<UcAd> coz(List<int> v, int? basamak) => [
          for (final a in jsonDecode(utf8.decode(v)) as List)
            UcAd(a[0] as String, (a[1] as num).toDouble(), (a[2] as num).toDouble(), basamak ?? (a[3] as num).toInt()),
        ];
    try {
      if (_buyuk == null) {
        final (_, v) = await YerBilgisi.indir('$adres/arazi-veri/tr/p/ad.json');
        if (v != null) _buyuk = coz(v, null);
      }
      final out = [...?_buyuk];
      if (koy) {
        for (final y in {(e - 0.15).floor(), (e + 0.15).floor()}) {
          for (final x in {(b - 0.2).floor(), (b + 0.2).floor()}) {
            final a = '$y/$x';
            if (!_koyler.containsKey(a)) {
              final (durum, v) = await YerBilgisi.indir('$adres/arazi-veri/tr/p/ad/$a.json');
              if (durum != 200 && durum != 404) continue;
              if (_koyler.length > 12) _koyler.remove(_koyler.keys.first);
              _koyler[a] = v == null ? const [] : coz(v, 4);
            }
            out.addAll(_koyler[a]!);
          }
        }
      }
      return out;
    } catch (x) {
      Gunluk.yaz('3D ADLAR okunamadı: $x');
      return _buyuk ?? const [];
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
  const UcAd(this.ad, this.enlem, this.boylam, this.basamak);
  final String ad;
  final double enlem, boylam;

  /// 0 büyük il, 1 il, 2 büyük ilçe, 3 ilçe, 4 köy ya da mahalle.
  final int basamak;
}

/// Kamera: bakılan nokta, 1 pikselin karşılığı (m), yön (radyan, 0 kuzey) ve eğim (radyan, pi/2 tepeden).
class UcBakis {
  const UcBakis(this.enlem, this.boylam, this.olcek, this.yon, this.egim);
  final double enlem, boylam, olcek, yon, egim;

  /// Uzaktan bakınca dağlar kaybolmasın diye yükseklik daha çok büyütülür.
  double get abarti => (1.5 * math.pow(olcek / 10, 0.36)).clamp(1.5, 13.0).toDouble();
  double get mx => 111320 * math.cos(enlem * math.pi / 180);
  static const my = 110574.0;

  /// Hücresi 1,8-3,6 piksel olan kademe.
  int get kademe => (math.log(olcek * 3.6 / 92.1) / math.ln2).floor().clamp(0, 6);
}

/// Bakılan yerin çevresindeki arazi: seyrek bir yükseklik ağı ve üstüne serilen ince resim.
class UcAlan {
  UcAlan._(this.kademe, this.s0, this.x0, this.rakim, this.resim, this.manzara, this.denizGorur);

  /// Pencerenin hücre sayısı; ağın bir gözü iki hücredir ([n] köşe), resim hücre başına iki pikseldir.
  static const m = 481, n = 241;
  final int kademe, s0, x0;

  /// Ağ köşelerinin yüksekliği (n x n).
  final Float32List rakim;
  final ui.Image resim;
  final bool manzara;

  /// Pencerede denizi gören yer var mı; yoksa manzara düğmesi çıkmaz.
  final bool denizGorur;

  double get hucre => (1 << kademe) / 1200;

  /// Pencerenin güneybatı köşesi. Uzak taraf dolsun diye bakılan yönde biraz ileri kaydırılır.
  static (int, int) kose(UcBakis b, int k) {
    final h = (1 << k) / 1200;
    const ileri = 40;
    return (
      (b.enlem / h + ileri * math.cos(b.yon)).floor() - m ~/ 2,
      (b.boylam / h + ileri * math.sin(b.yon) / math.cos(b.enlem * math.pi / 180)).floor() - m ~/ 2,
    );
  }

  /// Hiçbir kareye ulaşılamazsa null.
  static Future<UcAlan?> getir(UcVeri v, UcBakis b, {required bool manzara}) async {
    const kn = UcKare.n;
    final k = b.kademe;
    final (s0, x0) = kose(b, k);
    final yer = <(int, int)>[
      for (var y = (s0 / kn).floor(); y <= ((s0 + m - 1) / kn).floor(); y++)
        for (var x = (x0 / kn).floor(); x <= ((x0 + m - 1) / kn).floor(); x++) (y, x),
    ];
    final gelen = await Future.wait([for (final (y, x) in yer) v.kare(k, y, x)]);
    if (gelen.every((g) => g == null)) return null;
    final r = Int16List(m * m), s = Uint8List(m * m)..fillRange(0, m * m, 255), yp = Uint8List(m * m);
    for (var i = 0; i < yer.length; i++) {
      final g = gelen[i];
      if (g == null) continue;
      final ys = yer[i].$1 * kn - s0, xs = yer[i].$2 * kn - x0;
      final c0 = math.max(0, -xs), c1 = math.min(kn, m - xs);
      for (var a = math.max(0, -ys); a < kn && ys + a < m; a++) {
        final o = a * kn, h = (ys + a) * m + xs;
        r.setRange(h + c0, h + c1, g.rakim, o + c0);
        s.setRange(h + c0, h + c1, g.sinif, o + c0);
        yp.setRange(h + c0, h + c1, g.yapi, o + c0);
      }
    }
    final h = (1 << k) / 1200;
    final ex = b.abarti / (2 * h * b.mx), ey = b.abarti / (2 * h * UcBakis.my);
    final piksel = await _arkada(r, s, yp, ex, ey, manzara);
    final bitti = Completer<ui.Image>();
    ui.decodeImageFromPixels(piksel, m * 2, m * 2, ui.PixelFormat.rgba8888, bitti.complete);
    final ag = Float32List(n * n);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        // Doruk ezilmesin diye hücrenin kendisi ağır basar.
        final i = y * 2 * m + x * 2;
        final u = y > 0 && y < n - 1 && x > 0 && x < n - 1;
        ag[y * n + x] = u ? 0.5 * r[i] + 0.125 * (r[i - 1] + r[i + 1] + r[i - m] + r[i + m]) : r[i].toDouble();
      }
    }
    return UcAlan._(k, s0, x0, ag, await bitti.future, manzara, s.any((c) => c > 0 && c <= 72));
  }

  // Boyama uzun sürer; ekran takılmasın diye ayrı iş parçacığında yapılır.
  static Future<Uint8List> _arkada(Int16List r, Uint8List s, Uint8List yp, double ex, double ey, bool manzara) =>
      Isolate.run(() => boya(r, s, yp, ex, ey, manzara));

  /// Noktanın yüksekliği; pencere dışındaysa 0.
  double yukseklik(double e, double b) {
    final s = (e / hucre - s0) / 2 - 0.25, x = (b / hucre - x0) / 2 - 0.25;
    final i = s.floor(), j = x.floor();
    if (i < 0 || j < 0 || i >= n - 1 || j >= n - 1) return 0;
    final fs = s - i, fx = x - j, o = i * n + j;
    return (rakim[o] * (1 - fx) + rakim[o + 1] * fx) * (1 - fs) + (rakim[o + n] * (1 - fx) + rakim[o + n + 1] * fx) * fs;
  }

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

  /// Kutu ortalaması (yarıçap [c]), iki yönde.
  static Float32List _yay(Float32List a, int c) {
    var g = a;
    for (var yon = 0; yon < 2; yon++) {
      final o = Float32List(m * m), adim = yon == 0 ? 1 : m, sira = yon == 0 ? m : 1;
      for (var q = 0; q < m; q++) {
        final bas = q * sira;
        var t = g[bas] * c;
        for (var i = 0; i <= c; i++) {
          t += g[bas + i * adim];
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

  /// Ön çarpımlı RGBA, ilk satır güney. Işık kuzeybatıdan gelir; kenarlar saydamlaşıp sise karışır.
  static Uint8List boya(Int16List r, Uint8List s, Uint8List yp, double ex, double ey, bool manzara) {
    const g = m * 2;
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
        if (c == 255) continue;
        kara[i] = 1;
        final gx = (r[x < m - 1 ? i + 1 : i] - r[x > 0 ? i - 1 : i]) * ex;
        final gy = (r[y < m - 1 ? i + m : i] - r[y > 0 ? i - m : i]) * ey;
        final isik = ((gx * 0.6 - gy * 0.4 + 0.72) / math.sqrt(1 + gx * gx + gy * gy)).clamp(0.05, 1.25);
        double a, b, d;
        var k = 0.42 + 0.76 * isik;
        if (c == 253) {
          (a, b, d, k) = (52, 142, 178, 1);
        } else if (c == 254) {
          // Türkiye dışı: aynı renklerin solgunu
          final h = (r[i] / 10).round().clamp(0, 340) * 3;
          a = 104 * 0.62 + palet[h] * 0.38;
          b = 122 * 0.62 + palet[h + 1] * 0.38;
          d = 138 * 0.62 + palet[h + 2] * 0.38;
        } else if (manzara) {
          final q = mr[c == 0 ? 0 : c < 6 ? 1 : c < 18 ? 2 : 3];
          (a, b, d) = (q[0], q[1], q[2]);
        } else {
          final h = (r[i] / 10).round().clamp(0, 340) * 3;
          final y = math.min(yp[i] / 20, 1.0) * 0.8;
          a = palet[h] + (242 - palet[h]) * y;
          b = palet[h + 1] + (235 - palet[h + 1]) * y;
          d = palet[h + 2] + (224 - palet[h + 2]) * y;
        }
        R[i] = a * k;
        G[i] = b * k;
        B[i] = d * k;
      }
    }
    final kiyi = _yay(kara, 1), sig = _yay(_yay(kara, 3), 3);
    for (var y = 0; y < g; y++) {
      final fy = ((y - 0.5) / 2).clamp(0.0, m - 1.001), y0 = fy.floor(), ty = fy - y0;
      final dy = (y - m).abs() / m, dy4 = dy * dy * dy * dy;
      for (var x = 0; x < g; x++) {
        final dx = (x - m).abs() / m;
        final uz = math.sqrt(math.sqrt(dx * dx * dx * dx + dy4));
        if (uz >= 1) continue;
        final alfa = uz < 0.8 ? 1.0 : (1 - uz) * 5;
        final fx = ((x - 0.5) / 2).clamp(0.0, m - 1.001), x0 = fx.floor(), tx = fx - x0;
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
        final o = (y * g + x) * 4, al = alfa * alfa * (3 - 2 * alfa);
        out[o] = (math.min(a, 255) * al).round();
        out[o + 1] = (math.min(b, 255) * al).round();
        out[o + 2] = (math.min(d, 255) * al).round();
        out[o + 3] = (255 * al).round();
      }
    }
    return out;
  }
}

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
  UcCizer(this.a, this.b, this.adlar, {required this.taban, this.isaret, this.secili, this.kumeler = const [], this.alt, this.sagdanSola = false});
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

  /// Bütün ülkenin kaba arazisi: ince olan henüz gelmediyse altına çizilir.
  final UcAlan? alt;

  static const n = UcAlan.n;
  static final _siralar = <int, Uint16List>{};
  static final _poz = Float32List(n * n * 2);

  /// Köşelerin resimdeki yeri (hücre ortası).
  static final _doku = () {
    final o = Float32List(n * n * 2);
    for (var i = 0; i < n * n; i++) {
      o[2 * i] = (i % n) * 4 + 1;
      o[2 * i + 1] = (i ~/ n) * 4 + 1;
    }
    return o;
  }();
  static final _birim = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  static final _yazilar = <String, TextPainter>{};

  /// Uzaktan yakına üçgen sırası; bakış yönüne göre sekiz düzen vardır.
  static Uint16List _sira(bool satirOnce, bool sTers, bool xTers) =>
      _siralar.putIfAbsent((satirOnce ? 4 : 0) | (sTers ? 2 : 0) | (xTers ? 1 : 0), () {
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
    Offset nokta(double e, double bo) => iz.yer(e, bo, a.yukseklik(e, bo) - taban);

    if (alt case final x?) _ag(canvas, iz, x);
    _ag(canvas, iz, a);
    final h = a.hucre;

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
    final cap = UcAlan.m / 2 * h * 0.82;
    final ortaE = (a.s0 + UcAlan.m / 2) * h, ortaB = (a.x0 + UcAlan.m / 2) * h;
    final yaz = <(double, double, double, UcAd)>[];
    for (final (sira, y) in [if (secili case final x?) x, ...adlar].indexed) {
      final secik = secili != null && sira == 0;
      if (!secik && secili?.ad == y.ad) continue;
      if (!secik && (y.basamak > sinir || (y.enlem - ortaE).abs() > cap || (y.boylam - ortaB).abs() > cap)) continue;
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
  }

  /// Araziyi uzaktan yakına çizer.
  void _ag(Canvas canvas, UcIzdusum iz, UcAlan x) {
    final Offset(dx: mx, dy: my) = Offset(iz.mx, iz.my);
    final sy = iz.sy, cy = iz.cy, se = iz.se, ce = iz.ce, uzak = iz.uzak, ab = b.abarti;
    const odak = UcIzdusum.odak;
    final h = x.hucre, adx = 2 * h * b.mx, ady = 2 * h * UcBakis.my;
    final d0 = ((x.x0 + 0.5) * h - b.boylam) * b.mx, k0 = ((x.s0 + 0.5) * h - b.enlem) * UcBakis.my;
    final poz = _poz, r = x.rakim;
    var i = 0;
    for (var s = 0; s < n; s++) {
      final k = k0 + s * ady, ksy = k * sy, kcy = k * cy;
      for (var q = 0; q < n; q++, i++) {
        final d = d0 + q * adx, z = (r[i] - taban) * ab;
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
            textureCoordinates: _doku, indices: _sira(cy.abs() >= sy.abs(), cy > 0, sy > 0)),
        BlendMode.srcOver,
        Paint()
          ..shader = ImageShader(x.resim, TileMode.clamp, TileMode.clamp, _birim, filterQuality: FilterQuality.medium));
  }

  @override
  bool shouldRepaint(UcCizer e) => e.b != b || e.a != a || e.taban != taban || e.adlar != adlar || e.secili != secili || e.kumeler != kumeler || e.alt != alt;
}

/// Gezilebilen 3D Türkiye. Nokta verilirse oraya iner, verilmezse bütün ülkeyi gösterir.
class TurkiyeUcEkrani extends StatefulWidget {
  const TurkiyeUcEkrani({super.key, this.enlem, this.boylam, this.yer, this.veri});
  final double? enlem, boylam;
  final String? yer;
  final UcVeri? veri;

  @override
  State<TurkiyeUcEkrani> createState() => _TurkiyeUcEkraniState();
}

class _TurkiyeUcEkraniState extends State<TurkiyeUcEkrani> with SingleTickerProviderStateMixin {
  late final UcVeri _veri = widget.veri ?? UcVeri.genel;
  double _en = 1; // görünümün genişliği
  UcBakis? _b;
  UcAlan? _alan, _ulke;
  List<UcAd> _adlar = const [];
  double _taban = 0;
  bool _hata = false, _manzara = false, _isliyor = false, _tekrar = false;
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

  @override
  void dispose() {
    _ucus.dispose();
    _yazi.dispose();
    super.dispose();
  }

  void _basla(double en) {
    _en = en;
    final e = widget.enlem, b = widget.boylam;
    if (e != null && b != null) {
      _b = UcBakis(e, b, 420, -0.5, 1.15);
      _ucAc(UcBakis(e, b, 34, -0.2, 0.66), 3400);
    } else {
      _b = UcBakis(38.9, 35.2, _enUzak * 1.25, -0.35, 1.35);
      _ucAc(_butun, 2400);
    }
    _yenile().then((_) async {
      final u = await UcAlan.getir(_veri, _butun, manzara: false);
      if (mounted) setState(() => _ulke = u);
    });
  }

  void _ucAc(UcBakis hedef, int ms) {
    _nereden = _b!;
    _nereye = hedef;
    final uzaklik = math.sqrt(math.pow((hedef.enlem - _b!.enlem) * UcBakis.my, 2) + math.pow((hedef.boylam - _b!.boylam) * hedef.mx, 2));
    _yay = (uzaklik / (math.max(hedef.olcek, _b!.olcek) * 900) - 0.5).clamp(0.0, 60.0);
    _ucus.duration = Duration(milliseconds: ms);
    _ucus.forward(from: 0);
  }

  void _git(UcBakis b) {
    setState(() {
      _b = UcBakis(b.enlem.clamp(35.4, 42.4), b.boylam.clamp(25.4, 45.0), b.olcek.clamp(9.0, _enUzak * 1.3), b.yon,
          b.egim.clamp(0.36, 1.5));
      final a = _alan;
      if (a != null) _taban += (a.yukseklik(_b!.enlem, _b!.boylam) - _taban) * 0.18;
    });
    final a = _alan;
    if (a == null) return;
    final (s, x) = UcAlan.kose(_b!, _b!.kademe);
    if (_b!.kademe != a.kademe || (s - a.s0).abs() > 24 || (x - a.x0).abs() > 28) _yenile();
  }

  /// Bakışa göre yeni pencere hazırlar; yenisi gelene kadar eskisi durur.
  Future<void> _yenile() async {
    if (_isliyor) {
      _tekrar = true;
      return;
    }
    _isliyor = true;
    do {
      _tekrar = false;
      final b = _b!;
      final (a, adlar) = await (
        UcAlan.getir(_veri, b, manzara: _manzara),
        _veri.adlar(b.enlem, b.boylam, koy: b.olcek < 70),
      ).wait;
      if (!mounted) return;
      setState(() {
        _hata = a == null && _alan == null;
        if (a != null) {
          if (_alan == null) _taban = a.yukseklik(b.enlem, b.boylam);
          _alan = a;
        }
        _adlar = adlar;
      });
      if (a == null) break;
    } while (_tekrar);
    _isliyor = false;
  }

  /// İnce arazi bakılan yere yetişemediyse altta görünecek kaba arazi.
  UcAlan? get _alttaki {
    final a = _alan, b = _b;
    if (a == null || b == null || a == _ulke) return null;
    final (s, x) = UcAlan.kose(b, a.kademe);
    return b.kademe != a.kademe || (s - a.s0).abs() > 40 || (x - a.x0).abs() > 40 ? _ulke : null;
  }

  void _katman(bool m) {
    setState(() => _manzara = m);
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
    _ucAc(UcBakis(y.enlem, y.boylam, olcek.clamp(9.0, _enUzak), b.yon, 0.72), 2600);
  }

  Future<void> _ilceyeUc(YerSonuc y) async {
    // Sınır dikdörtgeninin ortası denize düşebilir; merkezin kendisi bilinirse oraya gidilir.
    final k = trFold(y.ad);
    final adlar = await _veri.adlar(y.merkezLat, y.merkezLon, koy: false);
    if (!mounted) return;
    final m = adlar
        .where((a) =>
            trFold(a.ad) == k && a.enlem > y.minLat && a.enlem < y.maxLat && a.boylam > y.minLon && a.boylam < y.maxLon)
        .firstOrNull;
    final en = (y.maxLon - y.minLon) * 88000, boy = (y.maxLat - y.minLat) * UcBakis.my;
    _yereUc(UcAd(y.ad, m?.enlem ?? y.merkezLat, m?.boylam ?? y.merkezLon, 0), math.max(en, boy) / _en * (y.ilMi ? 0.9 : 0.7));
  }

  void _dokun(Offset p, List<UcKume> kumeler) {
    final k = kumeler.where((k) => (k.bas - p).distance < 26).firstOrNull;
    if (k == null) return;
    final b = _b!;
    // Kalabalık işarette önce yaklaşılır; daha yaklaşılamıyorsa liste açılır.
    if (k.mulkler.length > 1 && b.olcek > 12) {
      final e = k.mulkler.map((m) => m.enlem!).reduce((x, y) => x + y) / k.mulkler.length;
      final bo = k.mulkler.map((m) => m.boylam!).reduce((x, y) => x + y) / k.mulkler.length;
      _ucAc(UcBakis(e, bo, math.max(9, b.olcek / 4), b.yon, b.egim), 1200);
      return;
    }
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
                Navigator.push(context, MaterialPageRoute(builder: (_) => MulkDetailScreen(id: m.id!)));
              },
            ),
        ]),
      ),
    );
  }

  Widget _sonuclar() {
    final yazi = _yazi.text.trim();
    final ilce = yazi.length < 2 ? const <YerSonuc>[] : _ilceler?.ara(yazi, sinir: 4) ?? const <YerSonuc>[];
    final yer = UcVeri.ara(_yerler, yazi, sinir: 12);
    if (yazi.length < 2) return const SizedBox();
    return Material(
      color: Renk.yuzey,
      child: ListView(padding: EdgeInsets.zero, children: [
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
            onTap: () => _yereUc(UcAd(y.ad, y.enlem, y.boylam, 4), 24),
          ),
        if (ilce.isEmpty && yer.isEmpty)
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
    Widget secim(String t, bool deger) => ChoiceChip(
          label: Text(t),
          selected: _manzara == deger,
          onSelected: (_) => _katman(deger),
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          selectedColor: _altin,
          backgroundColor: _lacivert.withValues(alpha: 0.85),
          side: BorderSide.none,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: _manzara == deger ? _lacivert : Colors.white),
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
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              if (_b == null) {
                _en = c.maxWidth;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _b == null) _basla(c.maxWidth);
                });
              }
              _en = c.maxWidth;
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
                                  _yenile();
                                },
                                child: Text(L.t('cevre.yenile'), style: const TextStyle(color: _altin))),
                          ]),
                        )
                      : const CircularProgressIndicator(color: _altin),
                );
              }
              final yakin = b.olcek < 130;
              final kumeler = UcKume.topla(mulkler, a, b, _taban, c.biggest);
              return Stack(fit: StackFit.expand, children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _dokun(d.localPosition, kumeler),
                  onDoubleTapDown: (d) {
                    final h = _yer(d.localPosition, c.biggest);
                    _ucAc(UcBakis(h.$1, h.$2, math.max(9, b.olcek / 3), b.yon, b.egim), 900);
                  },
                  onDoubleTap: () {},
                  onScaleStart: (_) {
                    _ucus.stop();
                    _ilkOlcek = _b!.olcek;
                    _sonDonus = 0;
                  },
                  onScaleUpdate: (d) {
                    final v = _b!, f = d.focalPointDelta;
                    if (d.pointerCount < 2) {
                      // Parmak haritayı tutup sürükler.
                      final sag = -f.dx * v.olcek, ileri = f.dy * v.olcek / math.sin(v.egim);
                      final cy = math.cos(v.yon), sy = math.sin(v.yon);
                      _git(UcBakis(v.enlem + (ileri * cy - sag * sy) / UcBakis.my, v.boylam + (sag * cy + ileri * sy) / v.mx,
                          v.olcek, v.yon, v.egim));
                    } else {
                      final don = d.rotation - _sonDonus;
                      _sonDonus = d.rotation;
                      _git(UcBakis(v.enlem, v.boylam, _ilkOlcek / d.scale, v.yon - don, v.egim + f.dy * 0.005));
                    }
                  },
                  child: ClipRect(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: UcCizer(a, b, _adlar,
                          taban: _taban,
                          secili: _secili,
                          kumeler: kumeler,
                          alt: _alttaki,
                          sagdanSola: Directionality.of(context) == TextDirection.rtl,
                          isaret: widget.enlem == null ? null : (widget.enlem!, widget.boylam!)),
                    ),
                  ),
                ),
                if (yakin && (a.denizGorur || _manzara))
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 60,
                    child: Wrap(spacing: 8, children: [secim(L.t('karne.arazi'), false), secim(L.t('uc.manzara'), true)]),
                  ),
                PositionedDirectional(
                  top: 0,
                  end: 8,
                  child: Column(children: [
                    dugme(Icons.public_rounded, L.t('uc.turkiye'), () => _ucAc(_butun, 1800)),
                    if (b.yon.abs() > 0.05)
                      dugme(Icons.navigation_rounded, L.t('uc.kuzey'),
                          () => _ucAc(UcBakis(b.enlem, b.boylam, b.olcek, 0, b.egim), 500)),
                  ]),
                ),
                if (_manzara && yakin)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration:
                            BoxDecoration(color: _lacivert.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(12)),
                        child: Wrap(spacing: 12, runSpacing: 5, alignment: WrapAlignment.center, children: [
                          for (final m in UcAlan.manzaraRenkleri.entries)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                  width: 13,
                                  height: 13,
                                  decoration: BoxDecoration(color: m.value, borderRadius: BorderRadius.circular(4))),
                              const SizedBox(width: 5),
                              Text(L.t('karne.manzara_${m.key}'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ]),
                        ]),
                      ),
                    ),
                  ),
                if (_arama) _sonuclar(),
              ]);
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text('${L.t('uc.gez')}\n${L.t('uc.buyutme')} © OpenStreetMap, Copernicus',
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9DB0CC), fontSize: 11, height: 1.4)),
          ),
        ]),
      ),
    );
  }

  /// Ekrandaki noktanın yaklaşık enlem ve boylamı (düz zemin sayılır).
  (double, double) _yer(Offset p, Size s) {
    final b = _b!;
    final x = p.dx - s.width / 2, y = s.height * 0.56 - p.dy;
    final se = math.sin(b.egim), ce = math.cos(b.egim);
    final ileri = (y * 760 / math.max(760 * se - y * ce, 60)) * b.olcek;
    final sag = x * (760 * b.olcek + ileri * ce) / 760;
    final cy = math.cos(b.yon), sy = math.sin(b.yon);
    return (b.enlem + (ileri * cy - sag * sy) / UcBakis.my, b.boylam + (sag * cy + ileri * sy) / b.mx);
  }
}
