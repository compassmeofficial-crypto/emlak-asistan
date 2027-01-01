import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'kat_bolgesi.dart';
import 'l10n.dart';
import 'theme.dart';
import 'turkiye_uc.dart';
import 'yatay.dart';

/// Noktanın çevresindeki yaklaşık 11 x 9 km'lik arazi: [n] x [n] köşe, satır 0 güney, sütun 0 batı.
/// Verisi ve boyası 3D Türkiye ile ortaktır (turkiye_uc.dart).
class AraziAlani {
  AraziAlani(this.p, this.enlem, {this.adlar = const []});

  static const n = 121, _yari = n ~/ 2;
  final UcPencere p;
  final double enlem;

  /// Alanın içindeki yerleşimler, dağlar ve sular.
  final List<UcAd> adlar;

  Int16List get rakim => p.rakim;

  /// Deniz, göl, baraj ya da geniş nehir.
  bool su(int i) => p.sinif[i] == 255 || p.sinif[i] == 253;

  static final _onbellek = <String, AraziAlani>{};

  /// Ulaşılamazsa null.
  static Future<AraziAlani?> getir(double e, double b, {UcVeri? veri}) async {
    final v = veri ?? UcVeri.genel;
    final anahtar = '${e.toStringAsFixed(3)},${b.toStringAsFixed(3)}';
    if (_onbellek[anahtar] case final a?) return a;
    final s0 = (e * 1200 + 1e-6).floor() - _yari, x0 = (b * 1200 + 1e-6).floor() - _yari;
    final (p, adlar) = await (v.pencere(0, s0, x0, n, tam: true), v.adlar(UcBakis(e, b, 25, 0, 1))).wait;
    if (p == null) return null;
    final h = p.hucre;
    final a = AraziAlani(p, e, adlar: [
      for (final y in adlar)
        if ((y.tur == null || const {'dag', 'gol', 'nehir', 'ada'}.contains(y.tur)) &&
            (y.tur == null || y.esik >= 25) &&
            y.enlem > (s0 + 2) * h &&
            y.enlem < (s0 + n - 2) * h &&
            y.boylam > (x0 + 2) * h &&
            y.boylam < (x0 + n - 2) * h)
          y,
    ]);
    if (_onbellek.length >= 4) _onbellek.remove(_onbellek.keys.first);
    return _onbellek[anahtar] = a;
  }

  /// Hücre başına piksel.
  static const ince = 16;

  /// [ayrinti]: sokaklar ve binalar da çizilir; küçük önizleme internet harcamasın diye onlarsızdır.
  /// [kat]: 0 arazi; 2 ya da 5 o kattan deniz manzarası. Ulaşılamazsa null.
  Future<ui.Image?> resim({int kat = 0, bool ayrinti = true, UcVeri? veri}) async {
    final v = veri ?? UcVeri.genel;
    var q = p;
    if (kat > 0) {
      final y = await v.pencere(p.kademe, p.s0, p.x0, p.w, tam: true);
      if (y == null || !await v.manzaraIsle(y, kat)) return null;
      q = y;
    }
    return (await UcResim.ciz(v, q,
      bs: 0,
      bx: 0,
      boy: n.toDouble(),
      son: n * ince,
      solma: false,
      manzara: kat > 0,
      abarti: AraziCizer.abarti,
      enlem: enlem,
      cizgi: 0,
      sokak: ayrinti,
      bina: ayrinti)).$1;
  }

  /// Bir hücrenin boyu (m): doğu-batı ve kuzey-güney.
  double get hucreX => 111320 / 1200 * math.cos(enlem * math.pi / 180);
  static const hucreY = 110574 / 1200;

  /// Alanın ölçüleri (km).
  double get enKm => (n - 1) * hucreX / 1000;
  double get boyKm => (n - 1) * hucreY / 1000;

  late final double enAlcak = rakim.reduce(math.min).toDouble(), enYuksek = rakim.reduce(math.max).toDouble();
}

/// Araziyi döndürülebilir maket gibi çizer. Derinlik tamponu yoktur: hücreler uzaktan yakına sıralanır.
class AraziCizer extends CustomPainter {
  AraziCizer(this.a, this.resim, {required this.yon, required this.egim, required this.yakinlik, this.eksen})
      : _dx = a.hucreX;

  final AraziAlani a;
  final ui.Image resim;

  /// Bakış yönü (radyan, 0 kuzey), yukarıdan bakış açısı ve yakınlaştırma.
  final double yon, egim, yakinlik;

  /// Verilirse kenarlara ölçü eksenleri çizilir.
  final EksenYazilari? eksen;
  final double _dx;

  static const n = AraziAlani.n, abarti = 1.5, _dy = AraziAlani.hucreY, _taban = -260.0;
  static final _siralar = <int, Uint16List>{};
  static final _birim = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  /// Köşelerin resimdeki yeri (hücre ortası).
  static final _doku = () {
    final o = Float32List(n * n * 2);
    for (var i = 0; i < n * n; i++) {
      o[2 * i] = (i % n + 0.5) * AraziAlani.ince;
      o[2 * i + 1] = (i ~/ n + 0.5) * AraziAlani.ince;
    }
    return o;
  }();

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
    // Eksenli tam ekranda alçak ekrana da sığar.
    final odak = math.min(size.width, size.height * (eksen == null ? 1.5 : 1.08)) * 1.42 * yakinlik;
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
        ui.Vertices.raw(VertexMode.triangles, poz, textureCoordinates: _doku, indices: _sira(satirOnce, cy > 0, sy > 0)),
        BlendMode.srcOver,
        Paint()
          ..shader = ImageShader(resim, TileMode.clamp, TileMode.clamp, _birim, filterQuality: FilterQuality.medium));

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
        final t = a.su(v) ? const Color(0xFF1B5A8C) : const Color(0xFF8A7355);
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

    if (eksen != null) _adlar(canvas, size, nokta, dip);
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
      e.yon != yon || e.egim != egim || e.yakinlik != yakinlik || e.resim != resim || e.eksen != eksen;

  /// Yer adları; üst üste binen yazılmaz.
  void _adlar(Canvas canvas, Size size, (double, double) Function(double, double, double) nokta, double dip) {
    const orta = (n - 1) / 2;
    final dolu = <Rect>[Rect.fromCenter(center: Offset(size.width / 2, nokta(0, 0, 0).$2), width: 40, height: 60)];
    for (final y in a.adlar) {
      final x = y.boylam * 1200 - a.p.x0 - 0.5, s = y.enlem * 1200 - a.p.s0 - 0.5;
      final h = (a.p.yukseklik(y.enlem, y.boylam) - dip) * abarti;
      final (px, py) = nokta((x - orta) * _dx, (s - orta) * _dy, h);
      final dogal = y.tur != null;
      final t = _yazilar.putIfAbsent('${y.tur}${y.ad}', () {
        if (_yazilar.length > 120) _yazilar.clear();
        return TextPainter(
            text: TextSpan(
                text: y.tur == 'dag' ? '▲ ${y.ad}' : y.ad,
                style: TextStyle(
                    color: y.tur == 'dag' ? const Color(0xFFFFE9CF) : dogal ? const Color(0xFFBFE6FF) : Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    fontStyle: dogal && y.tur != 'dag' ? FontStyle.italic : null,
                    fontFamily: Yazi.sans,
                    shadows: ucHale)),
            textDirection: TextDirection.ltr)
          ..layout();
      });
      final k = Rect.fromLTWH(px - t.width / 2, py - t.height - 4, t.width, t.height);
      if (k.left < 2 || k.right > size.width - 2 || dolu.any(k.inflate(2).overlaps)) continue;
      dolu.add(k);
      if (!dogal) canvas.drawCircle(Offset(px, py), 2.6, Paint()..color = const Color(0xFFE9B94E));
      t.paint(canvas, k.topLeft);
    }
  }

  static final _yazilar = <String, TextPainter>{};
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
  const AraziOnizleme({super.key, required this.enlem, required this.boylam, required this.yer, required this.manzaraVar, this.hazir, this.veri, this.onTap});
  final double enlem, boylam;
  final String yer;
  final bool manzaraVar;

  /// Verilirse maket sayfası yerine bu açılır.
  final VoidCallback? onTap;

  @visibleForTesting
  final AraziAlani? hazir;
  final UcVeri? veri;

  @override
  State<AraziOnizleme> createState() => _AraziOnizlemeState();
}

class _AraziOnizlemeState extends State<AraziOnizleme> with SingleTickerProviderStateMixin {
  AraziAlani? _alan;
  ui.Image? _resim;
  bool _bitti = false;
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
    _resim?.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    final e = widget.enlem, b = widget.boylam;
    final a = widget.hazir ?? await AraziAlani.getir(e, b, veri: widget.veri);
    if (!mounted || e != widget.enlem || b != widget.boylam) return;
    final r = await a?.resim(ayrinti: false, veri: widget.veri);
    if (!mounted || e != widget.enlem || b != widget.boylam) {
      r?.dispose();
      return;
    }
    final eski = _resim;
    setState(() {
      _alan = a;
      _resim = r;
      _bitti = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => eski?.dispose());
    if (a != null) _donus.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final a = _alan;
    if (a == null || _resim == null) {
      // Bilgisayarda yeri baştan ayrılır: gelince alttaki düğmeler kaymasın.
      if (widget.onTap == null || _bitti) return const SizedBox();
      return Container(
        height: 210,
        margin: const EdgeInsets.only(bottom: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFF0B1F3A), borderRadius: BorderRadius.circular(14)),
        child: const SizedBox.square(dimension: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFE9B94E))),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        label: L.t('uc.dugme'),
        child: GestureDetector(
          onTap: widget.onTap ?? () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => AraziUcEkrani(
                      enlem: widget.enlem, boylam: widget.boylam, yer: widget.yer, manzaraVar: widget.manzaraVar, hazir: a, veri: widget.veri))),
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
                      painter: AraziCizer(a, _resim!,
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
      {super.key, required this.enlem, required this.boylam, required this.yer, this.manzaraVar = true, this.hazir, this.veri});
  final double enlem, boylam;
  final String yer;

  /// Denizi uzak yerde manzara düğmesi çıkmaz.
  final bool manzaraVar;

  @visibleForTesting
  final AraziAlani? hazir;
  final UcVeri? veri;

  @override
  State<AraziUcEkrani> createState() => _AraziUcEkraniState();
}

class _AraziUcEkraniState extends State<AraziUcEkrani> with SingleTickerProviderStateMixin {
  AraziAlani? _alan;
  bool _hata = false;
  int _kat = 0;
  KatDurumu _durum = KatDurumu.belirsiz;
  bool _katAcik = false;
  ui.Image? _resim;
  EksenYazilari? _eksen;

  /// Arazi ve deniz manzarası resimleri.
  ui.Image? _duz;
  final _gorus = <int, ui.Image>{};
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
    KatBolgesi.yukle().then((v) {
      if (mounted) setState(() => _durum = v.durum(widget.enlem, widget.boylam));
    });
    _yukle();
  }

  @override
  void dispose() {
    _giris.dispose();
    _duz?.dispose();
    for (final r in _gorus.values) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _yukle() async {
    if (_hata) setState(() => _hata = false);
    final a = widget.hazir ?? await AraziAlani.getir(widget.enlem, widget.boylam, veri: widget.veri);
    if (!mounted) return;
    final r = await a?.resim(veri: widget.veri);
    if (!mounted) {
      r?.dispose();
      return;
    }
    setState(() {
      _alan = a;
      _hata = a == null;
      if (a != null) {
        _resim = _duz = r;
        _eksen = EksenYazilari(a);
      }
    });
    if (a != null) _giris.forward();
  }

  Future<void> _katman(int kat) async {
    setState(() => _kat = kat);
    if (kat > 0 && _gorus[kat] == null) {
      final r = await _alan!.resim(kat: kat, veri: widget.veri);
      if (!mounted || _gorus[kat] != null) return r?.dispose();
      if (r != null) _gorus[kat] = r;
    }
    if (!mounted) return;
    // İnternet yoksa arazide kalınır; araziyi manzara sanmasın.
    setState(() {
      if (_kat == kat && kat > 0 && _gorus[kat] == null) _kat = 0;
      _resim = _gorus[_kat] ?? _duz;
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = _alan;
    Widget secim(String t, int deger) => ChoiceChip(
          label: Text(t),
          selected: _kat == deger,
          onSelected: (_) => _katman(deger),
          showCheckmark: false,
          selectedColor: const Color(0xFFE9B94E),
          backgroundColor: const Color(0xFF14305A),
          side: BorderSide.none,
          labelStyle: TextStyle(
              fontWeight: FontWeight.w700, color: _kat == deger ? const Color(0xFF0B1F3A) : Colors.white),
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
                      secim(L.t('karne.arazi'), 0),
                      for (final n in [2, if (_durum == KatDurumu.yuksek || (_katAcik && _durum != KatDurumu.sinirli)) 5])
                        secim(L.t('uc.deniz_kat', {'n': KatBolgesi.metre(n)}), n),
                      if (_durum == KatDurumu.belirsiz && !_katAcik)
                        ActionChip(
                          label: Text(L.t('karne.daha_kat')),
                          onPressed: () {
                            _katAcik = true;
                            _katman(5);
                          },
                          backgroundColor: const Color(0xFF14305A),
                          side: BorderSide.none,
                          labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFB9C9E0)),
                        ),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Text('${_eksen!.ozet}${yatayTelefon(context) ? '  ·  ' : '\n'}${_eksen!.rakim}',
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
                        painter: AraziCizer(a, _resim!, yon: _yon, egim: _egim, yakinlik: _yakin, eksen: _eksen),
                      ),
                    ),
                  ),
                ),
                if (_kat > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Wrap(spacing: 14, runSpacing: 6, alignment: WrapAlignment.center, children: [
                      for (final m in UcResim.manzaraRenkleri.entries)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 14, height: 14, decoration: BoxDecoration(color: m.value, borderRadius: BorderRadius.circular(4))),
                          const SizedBox(width: 6),
                          Text(L.t('karne.manzara_${m.key}'), style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ]),
                    ]),
                  ),
                if (!yatayTelefon(context))
                  Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text('${L.t('uc.ipucu')}\n${L.t('uc.abarti')} ${L.t(_kat > 0 ? 'uc.manzara_not' : 'karne.arazi_notu')}${_kat > 0 ? ' ${L.t('karne.kat_notu')}' : ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF9DB0CC), fontSize: 11, height: 1.4)),
                ),
              ]),
      ),
    );
  }
}
