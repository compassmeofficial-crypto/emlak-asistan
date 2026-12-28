import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'gunluk.dart';
import 'harita_veri.dart';
import 'l10n.dart';
import 'theme.dart';
import 'turkiye_uc.dart';
import 'yer_bilgisi.dart';

/// Noktanın çevresindeki yaklaşık 11 x 9 km'lik arazi: [n] x [n] köşe, satır 0 güney, sütun 0 batı.
class AraziAlani {
  AraziAlani(this.rakim, this.gorus, this.yapi, this.enlem);

  static const n = 121, _yari = n ~/ 2;
  final Float32List rakim;

  /// Denizin göründüğü yön sayısı (0-72); 255 deniz.
  final Uint8List gorus;

  /// Yapıların kapladığı alan, %.
  final Uint8List yapi;
  final double enlem;

  bool deniz(int i) => gorus[i] == 255;

  /// Bir hücrenin boyu (m): doğu-batı ve kuzey-güney.
  double get hucreX => 111320 / 1200 * math.cos(enlem * math.pi / 180);
  static const hucreY = 110574 / 1200;

  /// Alanın ölçüleri (km).
  double get enKm => (n - 1) * hucreX / 1000;
  double get boyKm => (n - 1) * hucreY / 1000;

  late final double enAlcak = rakim.reduce(math.min), enYuksek = rakim.reduce(math.max);

  static final _onbellek = <String, AraziAlani>{};

  /// Ulaşılamazsa null.
  static Future<AraziAlani?> getir(double e, double b, {@visibleForTesting String? adres}) async {
    final anahtar = '${e.toStringAsFixed(3)},${b.toStringAsFixed(3)}';
    if (_onbellek[anahtar] case final a?) return a;
    final s0 = (e * 1200 + 1e-6).floor() - _yari, x0 = (b * 1200 + 1e-6).floor() - _yari;
    final kareler = <(int, int)>[
      for (var y = (s0 / 60).floor(); y <= ((s0 + n - 1) / 60).floor(); y++)
        for (var x = (x0 / 60).floor(); x <= ((x0 + n - 1) / 60).floor(); x++) (y, x),
    ];
    final gelen = await Future.wait([
      for (final (y, x) in kareler) YerBilgisi.indir('${adres ?? YerBilgisi.kok}/arazi-veri/tr/k/$y/$x.bin.gz'),
    ]);
    // Olmayan kare (404) açık denizdir; ulaşılamayan varsa ya da noktanın karesi yoksa çizilmez.
    if (gelen.any((g) => g.$1 != 200 && g.$1 != 404)) return null;
    final orta = HaritaVeri.kare(e, b);
    if (gelen[kareler.indexWhere((k) => '${k.$1}/${k.$2}' == orta)].$2 == null) return null;
    try {
      final a = birlestir({
        for (var i = 0; i < kareler.length; i++)
          if (gelen[i].$2 case final b?) kareler[i]: b,
      }, s0, x0, e);
      if (_onbellek.length >= 4) _onbellek.remove(_onbellek.keys.first);
      return _onbellek[anahtar] = a;
    } catch (x) {
      Gunluk.yaz('ARAZİ VERİSİ okunamadı: $x');
      return null;
    }
  }

  @visibleForTesting
  static AraziAlani birlestir(Map<(int, int), List<int>> kareler, int s0, int x0, double enlem) {
    final r = Float32List(n * n), g = Uint8List(n * n)..fillRange(0, n * n, 255), y = Uint8List(n * n);
    for (final k in kareler.entries) {
      final p = gzip.decode(k.value);
      for (var s = 0; s < 60; s++) {
        final hs = k.key.$1 * 60 + s - s0;
        if (hs < 0 || hs >= n) continue;
        var top = 0;
        for (var x = 0; x < 60; x++) {
          final o = s * 60 + x;
          top = (top + (p[o] | (p[3600 + o] << 8))) & 0xFFFF;
          final hx = k.key.$2 * 60 + x - x0;
          if (hx < 0 || hx >= n) continue;
          final h = hs * n + hx;
          g[h] = p[3 * 3600 + o];
          y[h] = p[5 * 3600 + o];
          r[h] = g[h] == 255 ? 0 : (top >= 0x8000 ? top - 0x10000 : top).toDouble();
        }
      }
    }
    return AraziAlani(r, g, y, enlem);
  }
}

const _manzaraRenkleri = {
  'yok': Color(0xFFC4CAD2),
  'az': Color(0xFFFAE8AA),
  'orta': Color(0xFFF0963C),
  'yuksek': Color(0xFFC82D3C),
};

/// Köşe renkleri; ışık kuzeybatıdan gelir.
Int32List araziRenkleri(AraziAlani a, {required bool manzara}) {
  const n = AraziAlani.n;
  final out = Int32List(n * n);
  final dx = 92.8 * math.cos(a.enlem * math.pi / 180);
  const dy = 92.1;
  double r(int s, int x) => a.rakim[s.clamp(0, n - 1) * n + x.clamp(0, n - 1)];
  const basamak = [0.0, 40, 150, 350, 700, 1500, 2600];
  const renk = [
    Color(0xFFA3AA68), Color(0xFF809A58), Color(0xFF66804E), Color(0xFF9E8A68), Color(0xFFA89A78), Color(0xFFBDB2A0), Color(0xFFF2F2F0),
  ];
  Color yukseklik(double v) {
    for (var i = 1; i < basamak.length; i++) {
      if (v <= basamak[i]) return Color.lerp(renk[i - 1], renk[i], (v - basamak[i - 1]) / (basamak[i] - basamak[i - 1]))!;
    }
    return renk.last;
  }

  for (var s = 0; s < n; s++) {
    for (var x = 0; x < n; x++) {
      final i = s * n + x;
      Color c;
      if (a.deniz(i)) {
        // Kıyıya yakın su açık renktir.
        var kiyi = 4;
        for (var ds = -3; ds <= 3; ds++) {
          for (var dc = -3; dc <= 3; dc++) {
            final ss = s + ds, xx = x + dc;
            if (ss < 0 || xx < 0 || ss >= n || xx >= n || a.deniz(ss * n + xx)) continue;
            kiyi = math.min(kiyi, math.max(ds.abs(), dc.abs()));
          }
        }
        c = Color.lerp(const Color(0xFF45AFC4), const Color(0xFF12406F), (kiyi - 1) / 3)!;
      } else {
        final gx = (r(s, x + 1) - r(s, x - 1)) * 1.5 / (2 * dx), gy = (r(s + 1, x) - r(s - 1, x)) * 1.5 / (2 * dy);
        final isik = ((gx * 0.6 - gy * 0.4 + 0.7) / math.sqrt(1 + gx * gx + gy * gy)).clamp(0.05, 1.2);
        if (manzara) {
          final g = a.gorus[i];
          c = _manzaraRenkleri[YerBilgisi(gorus: g).manzara]!;
        } else {
          c = Color.lerp(yukseklik(a.rakim[i]), const Color(0xFFEFE8DE), (a.yapi[i] / 22).clamp(0.0, 1.0) * 0.8)!;
        }
        final k = 0.42 + 0.76 * isik;
        c = Color.from(
            alpha: 1, red: (c.r * k).clamp(0, 1), green: (c.g * k).clamp(0, 1), blue: (c.b * k).clamp(0, 1));
      }
      out[i] = c.toARGB32();
    }
  }
  return out;
}

/// Araziyi döndürülebilir maket gibi çizer. Derinlik tamponu yoktur: hücreler uzaktan yakına sıralanır.
class AraziCizer extends CustomPainter {
  AraziCizer(this.a, this.renkler, {required this.yon, required this.egim, required this.yakinlik, this.eksen})
      : _dx = a.hucreX;

  final AraziAlani a;
  final Int32List renkler;

  /// Bakış yönü (radyan, 0 kuzey), yukarıdan bakış açısı ve yakınlaştırma.
  final double yon, egim, yakinlik;

  /// Verilirse kenarlara ölçü eksenleri çizilir.
  final EksenYazilari? eksen;
  final double _dx;

  static const n = AraziAlani.n, abarti = 1.5, _dy = AraziAlani.hucreY, _taban = -260.0;
  static final _siralar = <int, Uint16List>{};

  /// Uzaktan yakına üçgen sırası; bakış yönüne göre sekiz düzen vardır.
  static Uint16List _sira(bool satirOnce, bool sTers, bool xTers) =>
      _siralar.putIfAbsent((satirOnce ? 4 : 0) | (sTers ? 2 : 0) | (xTers ? 1 : 0), () {
        final o = Uint16List((n - 1) * (n - 1) * 6);
        var k = 0;
        for (var p = 0; p < n - 1; p++) {
          for (var q = 0; q < n - 1; q++) {
            final s0 = satirOnce ? p : q, x0 = satirOnce ? q : p;
            final s = sTers ? n - 2 - s0 : s0, x = xTers ? n - 2 - x0 : x0;
            final i = s * n + x;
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

  @override
  void paint(Canvas canvas, Size size) {
    final dip = a.enAlcak;
    final sy = math.sin(yon), cy = math.cos(yon), se = math.sin(egim), ce = math.cos(egim);
    const orta = (n - 1) / 2;
    final yari = orta * math.max(_dx, _dy);
    final uzak = yari * 3.4;
    final odak = math.min(size.width, size.height * 1.5) * 1.42 * yakinlik;
    final mx = size.width / 2, my = size.height * 0.52;

    // Doğu, kuzey, yukarı -> ekran
    (double, double) nokta(double d, double k, double h) {
      final sag = d * cy - k * sy, ileri = d * sy + k * cy;
      final yuk = h * ce + ileri * se, der = uzak + ileri * ce - h * se;
      final o = odak / math.max(der, uzak * 0.12);
      return (mx + sag * o, my - yuk * o);
    }

    final poz = Float32List(n * n * 2);
    for (var s = 0; s < n; s++) {
      for (var x = 0; x < n; x++) {
        final i = s * n + x;
        final (px, py) = nokta((x - orta) * _dx, (s - orta) * _dy, (a.rakim[i] - dip) * abarti);
        poz[2 * i] = px;
        poz[2 * i + 1] = py;
      }
    }
    // İleri yön (sy, cy): uzak hücre önce çizilir.
    final satirOnce = cy.abs() >= sy.abs();
    final beyaz = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawVertices(
        ui.Vertices.raw(VertexMode.triangles, poz, colors: renkler, indices: _sira(satirOnce, cy > 0, sy > 0)),
        BlendMode.modulate,
        beyaz);

    // Maketin bize bakan yan yüzleri.
    void yan(int Function(int) kose, double isik) {
      final p = Float32List(n * 4), r = Int32List(n * 2), o = Uint16List((n - 1) * 6);
      for (var i = 0; i < n; i++) {
        final v = kose(i), s = v ~/ n, x = v % n;
        final (ax, ay) = nokta((x - orta) * _dx, (s - orta) * _dy, _taban);
        p[4 * i] = poz[2 * v];
        p[4 * i + 1] = poz[2 * v + 1];
        p[4 * i + 2] = ax;
        p[4 * i + 3] = ay;
        final t = a.deniz(v) ? const Color(0xFF1B5A8C) : const Color(0xFF8A7355);
        r[2 * i] = Color.lerp(const Color(0xFF000000), t, isik)!.toARGB32();
        r[2 * i + 1] = Color.lerp(const Color(0xFF000000), t, isik * 0.45)!.toARGB32();
        if (i < n - 1) {
          o.setAll(6 * i, [2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 1, 2 * i + 3, 2 * i + 2]);
        }
      }
      canvas.drawVertices(
          ui.Vertices.raw(VertexMode.triangles, p, colors: r, indices: o), BlendMode.modulate, beyaz);
    }

    if (cy > 0.02) yan((i) => i, 0.85); // güney
    if (cy < -0.02) yan((i) => (n - 1) * n + i, 0.7); // kuzey
    if (sy > 0.02) yan((i) => i * n, 1); // batı
    if (sy < -0.02) yan((i) => i * n + n - 1, 0.6); // doğu

    if (eksen case final y?) _eksenler(canvas, size, y, nokta, dip, sy, cy);

    // Seçilen nokta
    final h0 = (a.rakim[(n ~/ 2) * n + n ~/ 2] - dip) * abarti;
    final (bx, by) = nokta(0, 0, h0);
    final (tx, ty) = nokta(0, 0, h0 + 420);
    canvas.drawLine(Offset(bx, by), Offset(tx, ty), Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5);
    canvas.drawCircle(Offset(bx, by), 3.5, beyaz);
    canvas.drawCircle(Offset(tx, ty), 9, beyaz);
    canvas.drawCircle(Offset(tx, ty), 6.5, Paint()..color = const Color(0xFFDC2626));
  }

  @override
  bool shouldRepaint(AraziCizer e) =>
      e.yon != yon || e.egim != egim || e.yakinlik != yakinlik || e.renkler != renkler || e.eksen != eksen;

  static const _xRengi = Color(0xFFFF6B6B), _yRengi = Color(0xFF5BE08A), _zRengi = Color(0xFF6CB8FF);

  static TextPainter _metin(String s, Color renk, double boy) => TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: renk, fontSize: boy, fontWeight: FontWeight.w700, fontFamily: Yazi.sans)),
      textDirection: L.sagdanSola ? TextDirection.rtl : TextDirection.ltr)
    ..layout();

  /// Bize bakan iki kenarda X (doğu-batı) ve Y (kuzey-güney) kilometreleri, yandaki köşede Z (rakım).
  void _eksenler(Canvas canvas, Size size, EksenYazilari yazi, (double, double) Function(double, double, double) nokta, double dip,
      double sy, double cy) {
    const orta = (n - 1) / 2;
    final ex = orta * _dx, ey = orta * _dy;
    final gy = cy >= 0 ? -1.0 : 1.0, gx = sy >= 0 ? -1.0 : 1.0; // bize bakan kenarlar
    Offset yer(double d, double k, double h) {
      final (x, y) = nokta(d, k, h);
      return Offset(x, y);
    }

    final dolu = <Rect>[];
    void yazdir(TextPainter t, Offset o, {bool zemin = false}) {
      final k = Rect.fromCenter(center: o, width: t.width + 4, height: t.height);
      if (dolu.any(k.overlaps)) return;
      dolu.add(k);
      if (zemin) {
        canvas.drawRRect(RRect.fromRectAndRadius(k, const Radius.circular(4)), Paint()..color = const Color(0xCC0B1F3A));
      }
      t.paint(canvas, k.center - Offset(t.width / 2, t.height / 2));
    }

    // Ölçü yazısı kenara paralel durur, baş aşağı olmaz.
    void boyunca(TextPainter t, Offset o, double aci, Color zemin) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(math.cos(aci) < -1e-6 ? aci + math.pi : aci);
      final k = Rect.fromCenter(center: Offset.zero, width: t.width + 14, height: t.height + 6);
      canvas.drawRRect(RRect.fromRectAndRadius(k, const Radius.circular(7)), Paint()..color = zemin);
      t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
      canvas.restore();
    }

    void ok(Offset a, Offset b, Color renk) {
      final p = Paint()
        ..color = renk
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(a, b, p);
      final y = (b - a).direction;
      for (final v in const [2.6, -2.6]) {
        canvas.drawLine(b, b + Offset.fromDirection(y + v, 9), p);
      }
    }

    // Yatay eksen: a'dan b'ye, [dis] kenardan dışarı yön. Ölçü her zaman batıdan ve güneyden başlar.
    void yatay(Offset Function(double t, double uzak) p, double km, Color renk, String ad, String harf) {
      final a = p(0, 0.05), b = p(1.05, 0.05);
      final cizgi = Paint()
        ..color = renk
        ..strokeWidth = 1.8;
      if ((b - a).distance > 60) {
        final t = _metin(ad, Colors.white, 12.5), aci = (b - a).direction;
        final disari = p(0.5, 0.2) - p(0.5, 0);
        final dik = Offset.fromDirection(aci + math.pi / 2);
        final yon = dik.dx * disari.dx + dik.dy * disari.dy < 0 ? -1.0 : 1.0;
        if (t.width + 14 < (b - a).distance) {
          boyunca(t, p(0.5, 0.05) + dik * (yon * 40), aci, renk.withValues(alpha: 0.32));
        }
        yazdir(_metin(harf, renk, 15), b + dik * (yon * 15));
        final adim = (b - a).distance / km > 26 ? 1 : 2;
        for (var i = 0; i <= km; i += adim) {
          final u = p(i / km, 0.05), v = p(i / km, 0.085);
          canvas.drawLine(u, v, cizgi);
          final y = v - u;
          yazdir(_metin('$i', renk, 11), v + Offset.fromDirection(y.direction, 9));
        }
      }
      ok(a, b, renk);
    }

    yatay((t, u) => yer(ex * (2 * t - 1), gy * (ey + ex * 2 * u), _taban), a.enKm, _xRengi, yazi.x, 'X');
    yatay((t, u) => yer(gx * (ex + ex * 2 * u), ey * (2 * t - 1), _taban), a.boyKm, _yRengi, yazi.y, 'Y');

    // Z: öndeki köşenin iki yanındaki köşelerden, öteki eksenin oku bitmeyen.
    final (kx, ky) = gy < 0 && gx > 0 ? (-gx * ex, gy * ey) : (gx * ex, -gy * ey);
    // Alçak arazide de okunsun diye eksen araziden yukarı uzar.
    final tepe = math.max((a.enYuksek - dip) * 1.12, 0.4 * ey / abarti);
    final adim = [50, 100, 200, 500, 1000, 2000].firstWhere((v) => tepe / v <= 4, orElse: () => 2000);
    final ust = yer(kx, ky, tepe * abarti), alt = yer(kx, ky, _taban);
    if ((ust - alt).distance < 30) return;
    final sola = alt.dx < size.width / 2 ? -1.0 : 1.0;
    final enGenis = _metin(yazi.metre(dip + tepe), _zRengi, 11).width + 14;
    // Kenarda yer yoksa rakamlar içeri yazılır.
    final yan = (sola < 0 ? math.min(alt.dx, ust.dx) : size.width - math.max(alt.dx, ust.dx)) < enGenis ? -sola : sola;
    for (var h = (dip / adim).ceil() * adim; h <= dip + tepe * 0.97; h += adim) {
      final u = yer(kx, ky, (h - dip) * abarti);
      canvas.drawLine(u, u + Offset(6 * yan, 0), Paint()
        ..color = _zRengi
        ..strokeWidth = 1.8);
      final t = _metin(yazi.metre(h), _zRengi, 11);
      yazdir(t, u + Offset((10 + t.width / 2) * yan, 0), zemin: true);
    }
    ok(alt, ust, _zRengi);
    yazdir(_metin('Z', _zRengi, 15), ust + const Offset(0, -13));
  }
}

/// Eksenlerde yazılanlar, uygulamanın dilinde.
class EksenYazilari {
  EksenYazilari(AraziAlani a)
      : x = '${L.t('uc.dogu_bati')} ${_km(a.enKm)}',
        y = '${L.t('uc.kuzey_guney')} ${_km(a.boyKm)}',
        ozet = '${_sayi(a.enKm, 1)} × ${_km(a.boyKm)}  ·  ${_sayi(a.enKm * a.boyKm, 0)} km²',
        rakim = '${L.t('karne.rakim')} ${_sayi(a.enAlcak, 0)} – ${_sayi(a.enYuksek, 0)} m';
  final String x, y, ozet, rakim;
  String metre(num v) => '${_sayi(v, 0)} m';

  static String _sayi(num v, int basamak) =>
      (NumberFormat.decimalPattern(L.intlYerel)
            ..minimumFractionDigits = basamak
            ..maximumFractionDigits = basamak)
          .format(v);
  static String _km(double v) => '${_sayi(v, 1)} km';
}

/// Karnenin tepesinde kendiliğinden açılan küçük maket: bir kez döner ve durur, dokununca tam ekran açılır.
/// Veri gelmezse yer kaplamaz.
class AraziOnizleme extends StatefulWidget {
  const AraziOnizleme({super.key, required this.enlem, required this.boylam, required this.yer, required this.manzaraVar, this.hazir});
  final double enlem, boylam;
  final String yer;
  final bool manzaraVar;

  @visibleForTesting
  final AraziAlani? hazir;

  @override
  State<AraziOnizleme> createState() => _AraziOnizlemeState();
}

class _AraziOnizlemeState extends State<AraziOnizleme> with SingleTickerProviderStateMixin {
  AraziAlani? _alan;
  Int32List? _renk;
  late final AnimationController _donus = AnimationController(vsync: this, duration: const Duration(seconds: 7));

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void didUpdateWidget(AraziOnizleme eski) {
    super.didUpdateWidget(eski);
    if (eski.enlem != widget.enlem || eski.boylam != widget.boylam) _yukle();
  }

  @override
  void dispose() {
    _donus.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    final e = widget.enlem, b = widget.boylam;
    final a = widget.hazir ?? await AraziAlani.getir(e, b);
    if (!mounted || e != widget.enlem || b != widget.boylam) return;
    setState(() {
      _alan = a;
      _renk = a == null ? null : araziRenkleri(a, manzara: false);
    });
    if (a != null) _donus.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final a = _alan;
    if (a == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        label: L.t('uc.dugme'),
        child: GestureDetector(
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AraziUcEkrani(
                      enlem: widget.enlem, boylam: widget.boylam, yer: widget.yer, manzaraVar: widget.manzaraVar, hazir: a))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              height: 210,
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1B3F70), Color(0xFF0B1F3A)])),
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _donus,
                    builder: (_, _) => CustomPaint(
                      painter: AraziCizer(a, _renk!,
                          yon: -1.3 + 1.0 * Curves.easeInOutSine.transform(_donus.value), egim: 0.6, yakinlik: 0.86),
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFE9B94E), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.view_in_ar_rounded, size: 16, color: Color(0xFF0B1F3A)),
                      const SizedBox(width: 6),
                      Text(L.t('uc.dugme'),
                          style: const TextStyle(color: Color(0xFF0B1F3A), fontSize: 12, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Haritada seçilen noktanın çevrilebilen 3D arazisi.
class AraziUcEkrani extends StatefulWidget {
  const AraziUcEkrani(
      {super.key, required this.enlem, required this.boylam, required this.yer, this.manzaraVar = true, this.hazir});
  final double enlem, boylam;
  final String yer;

  /// Denizi uzak yerde manzara düğmesi çıkmaz.
  final bool manzaraVar;

  @visibleForTesting
  final AraziAlani? hazir;

  @override
  State<AraziUcEkrani> createState() => _AraziUcEkraniState();
}

class _AraziUcEkraniState extends State<AraziUcEkrani> with SingleTickerProviderStateMixin {
  AraziAlani? _alan;
  bool _hata = false, _manzara = false;
  Int32List? _renk;
  EksenYazilari? _eksen;
  double _yon = 0, _egim = 0.73, _yakin = 0.74, _ilkYakin = 1;

  // Açılışta maket kendi etrafında biraz döner; dokununca durur.
  late final AnimationController _giris =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
        ..addListener(() => setState(() {
              final t = Curves.easeOutCubic.transform(_giris.value);
              _yon = -1.1 + 0.75 * t;
              _egim = 1.25 - 0.52 * t;
              _yakin = 0.62 + 0.12 * t;
            }));

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void dispose() {
    _giris.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    if (_hata) setState(() => _hata = false);
    final a = widget.hazir ?? await AraziAlani.getir(widget.enlem, widget.boylam);
    if (!mounted) return;
    setState(() {
      _alan = a;
      _hata = a == null;
      if (a != null) {
        _renk = araziRenkleri(a, manzara: _manzara);
        _eksen = EksenYazilari(a);
      }
    });
    if (a != null) _giris.forward();
  }

  void _katman(bool manzara) => setState(() {
        _manzara = manzara;
        _renk = araziRenkleri(_alan!, manzara: manzara);
      });

  @override
  Widget build(BuildContext context) {
    final a = _alan;
    Widget secim(String t, bool deger) => ChoiceChip(
          label: Text(t),
          selected: _manzara == deger,
          onSelected: (_) => _katman(deger),
          showCheckmark: false,
          selectedColor: const Color(0xFFE9B94E),
          backgroundColor: const Color(0xFF14305A),
          side: BorderSide.none,
          labelStyle: TextStyle(
              fontWeight: FontWeight.w700, color: _manzara == deger ? const Color(0xFF0B1F3A) : Colors.white),
        );
    return Scaffold(
      backgroundColor: const Color(0xFF0B1F3A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1F3A),
        foregroundColor: Colors.white,
        title: Text(widget.yer, style: Yazi.baslik.copyWith(color: Colors.white, fontSize: 18)),
        actions: [
          IconButton(
            tooltip: L.t('uc.turkiye'),
            icon: const Icon(Icons.public_rounded),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => TurkiyeUcEkrani(enlem: widget.enlem, boylam: widget.boylam, yer: widget.yer))),
          ),
        ],
      ),
      body: SafeArea(
        child: a == null
            ? Center(
                child: _hata
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(L.t('cevre.hata'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                          TextButton(
                              onPressed: _yukle,
                              child: Text(L.t('cevre.yenile'), style: const TextStyle(color: Color(0xFFE9B94E)))),
                        ]),
                      )
                    : const CircularProgressIndicator(color: Color(0xFFE9B94E)))
            : Column(children: [
                if (widget.manzaraVar)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                      secim(L.t('karne.arazi'), false),
                      secim(L.t('uc.manzara'), true),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Text('${_eksen!.ozet}\n${_eksen!.rakim}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.45, fontWeight: FontWeight.w700)),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (_) {
                      _giris.stop();
                      _ilkYakin = _yakin;
                    },
                    onScaleUpdate: (d) => setState(() {
                      _yon -= d.focalPointDelta.dx * 0.008;
                      _egim = (_egim + d.focalPointDelta.dy * 0.006).clamp(0.18, 1.5);
                      if (d.pointerCount > 1) _yakin = (_ilkYakin * d.scale).clamp(0.6, 4.0);
                    }),
                    child: ClipRect(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: AraziCizer(a, _renk!, yon: _yon, egim: _egim, yakinlik: _yakin, eksen: _eksen),
                      ),
                    ),
                  ),
                ),
                if (_manzara)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Wrap(spacing: 14, runSpacing: 6, alignment: WrapAlignment.center, children: [
                      for (final m in _manzaraRenkleri.entries)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 14, height: 14, decoration: BoxDecoration(color: m.value, borderRadius: BorderRadius.circular(4))),
                          const SizedBox(width: 6),
                          Text(L.t('karne.manzara_${m.key}'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ]),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text('${L.t('uc.ipucu')}\n${L.t('uc.abarti')} ${L.t('karne.arazi_notu')}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF9DB0CC), fontSize: 11, height: 1.4)),
                ),
              ]),
      ),
    );
  }
}
