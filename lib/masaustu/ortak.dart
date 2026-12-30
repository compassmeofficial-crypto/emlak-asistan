import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n.dart';
import '../models.dart';
import '../theme.dart' show Yazi;
import '../widgets.dart';

/// Masaüstü tasarımının renkleri (lacivert zemin, altın vurgu).
class MR {
  static const zemin = Color(0xFF06111F);
  static const altin = Color(0xFFE9B94E);
  static const altinAcik = Color(0xFFF6D88A);
  static const lacivert = Color(0xFF0B1F3A);
  static const yazi = Color(0xFFE8EEF8);
  static const ikincil = Color(0xFFC9D4E8);
  static const soluk = Color(0xFF8FA0BC);
  static const etiket = Color(0xFF6F82A3);
  static const yesil = Color(0xFF34D399);
  static const kirmizi = Color(0xFFFB7185);
  static const mavi = Color(0xFF60A5FA);
  static const mor = Color(0xFFA78BFA);
  static const cizgi = Color(0x0FFFFFFF);
  static const altinGradyan = LinearGradient(colors: [altin, altinAcik]);
}

/// Mülk ve müşteri için sabit, ada göre değişen renk.
const _paletler = [
  [Color(0xFF14B8A6), Color(0xFF0F766E)],
  [Color(0xFFFBBF24), Color(0xFFF59E0B)],
  [Color(0xFF60A5FA), Color(0xFF2563EB)],
  [Color(0xFFF472B6), Color(0xFFDB2777)],
  [Color(0xFF67E8F9), Color(0xFF0891B2)],
  [Color(0xFF4ADE80), Color(0xFF16A34A)],
  [Color(0xFFA78BFA), Color(0xFF7C3AED)],
  [Color(0xFFF87171), Color(0xFFDC2626)],
];
LinearGradient renkGradyan(Object? anahtar) {
  final p = _paletler[(anahtar.hashCode & 0x7fffffff) % _paletler.length];
  return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: p);
}

Color renkTek(Object? anahtar) => _paletler[(anahtar.hashCode & 0x7fffffff) % _paletler.length][1];

String basHarfler(String ad) {
  final p = ad.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p.first.characters.first.toUpperCase();
  return (p.first.characters.first + p.last.characters.first).toUpperCase();
}

/// Kısa tutar: 12,5 M ₺ / 380 B ₺.
String kisaTl(num v) {
  final a = v.abs();
  if (a >= 1e6) return '${L.sayi(v / 1e6, a >= 1e7 ? 1 : 2)} M ₺';
  if (a >= 1e3) return '${L.sayi(v / 1e3, 0)} B ₺';
  return tl(v);
}

String fiyatMetni(Mulk m) => '${tl(m.fiyat)}${m.islem == 'kiralik' ? L.t('ortak.her_ay') : ''}';

String tarihKisa(DateTime d) => DateFormat('dd.MM.yyyy', L.intlYerel).format(d);

/// Durum rozetinin renkleri.
(Color, Color) durumRenk(String durum) => switch (durum) {
  'aktif' => (const Color(0x2E34D399), const Color(0xFF6EE7B7)),
  'satildi' => (const Color(0x2EFACC15), const Color(0xFFFDE68A)),
  'kiralandi' => (const Color(0x2E60A5FA), const Color(0xFFBFDBFE)),
  _ => (const Color(0x2E94A3B8), const Color(0xFFCBD5E1)),
};

String durumAdi(String d) => switch (d) {
  'aktif' => L.t('portfolio.aktif'),
  'satildi' => L.t('portfolio.satildi'),
  'kiralandi' => L.t('portfolio.kiralandi'),
  _ => L.t('portfolio.pasif'),
};

/// Kart görünümlü panel (tasarımdaki .kart).
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.vurgu = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool vurgu;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment(-0.6, -1),
          end: Alignment(0.6, 1),
          colors: [Color(0xFF0F2444), Color(0xFF0B1C36)],
        ),
        border: Border.all(color: vurgu ? const Color(0x80E9B94E) : const Color(0x2EE9B94E)),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 30, offset: Offset(0, 10))],
      ),
      child: child,
    );
  }
}

/// Panel başlığı: solda başlık, sağda isteğe bağlı küçük yazı ya da düğme.
class PanelBaslik extends StatelessWidget {
  const PanelBaslik(this.baslik, {super.key, this.sag, this.altBosluk = 12});
  final String baslik;
  final Widget? sag;
  final double altBosluk;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: altBosluk),
      child: Row(
        children: [
          Expanded(
            child: Text(
              baslik,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
          if (sag != null) sag!,
        ],
      ),
    );
  }
}

class SolukYazi extends StatelessWidget {
  const SolukYazi(this.metin, {super.key, this.boyut = 12, this.renk = MR.soluk, this.kalin = false});
  final String metin;
  final double boyut;
  final Color renk;
  final bool kalin;
  @override
  Widget build(BuildContext context) => Text(
    metin,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: boyut, color: renk, fontWeight: kalin ? FontWeight.w700 : FontWeight.w400),
  );
}

/// Hap biçimli seçim düğmesi.
class Cip extends StatelessWidget {
  const Cip(this.metin, {super.key, this.secili = false, this.onTap, this.renk});
  final String metin;
  final bool secili;
  final VoidCallback? onTap;
  final Color? renk;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: secili ? MR.altin : Colors.white.withValues(alpha: 0.07),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            metin,
            style: TextStyle(
              fontSize: 13,
              fontWeight: secili ? FontWeight.w800 : FontWeight.w600,
              color: secili ? MR.lacivert : (renk ?? MR.ikincil),
            ),
          ),
        ),
      ),
    );
  }
}

/// Küçük renkli etiket.
class Rozet extends StatelessWidget {
  const Rozet(this.metin, this.zemin, this.renk, {super.key});
  final String metin;
  final Color zemin, renk;

  Rozet.durum(String durum, {super.key})
    : metin = durumAdi(durum),
      zemin = durumRenk(durum).$1,
      renk = durumRenk(durum).$2;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(color: zemin, borderRadius: BorderRadius.circular(999)),
    child: Text(metin, maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: renk)),
  );
}

/// Altın dolgulu ana düğme.
class AltinDugme extends StatelessWidget {
  const AltinDugme(this.metin, {super.key, required this.onTap, this.yukseklik = 40, this.ikon});
  final String metin;
  final VoidCallback? onTap;
  final double yukseklik;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Ink(
          height: yukseklik,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: MR.altinGradyan,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Color(0x40E9B94E), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (ikon != null) ...[Icon(ikon, size: 17, color: MR.lacivert), const SizedBox(width: 6)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    metin,
                    maxLines: 1,
                    style: const TextStyle(color: MR.lacivert, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Çerçeveli ikincil düğme.
class CizgiDugme extends StatelessWidget {
  const CizgiDugme(this.metin, {super.key, required this.onTap, this.yukseklik = 40, this.ikon});
  final String metin;
  final VoidCallback? onTap;
  final double yukseklik;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0x2EFFFFFF)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: yukseklik,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (ikon != null) Icon(ikon, size: 17, color: Colors.white),
              if (ikon != null && metin.isNotEmpty) const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    metin,
                    maxLines: 1,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sayfanın üstündeki büyük başlık ve sağındaki düğmeler.
class SayfaBasligi extends StatelessWidget {
  const SayfaBasligi(this.baslik, {super.key, this.alt = '', this.orta = const [], this.sag = const []});
  final String baslik;
  final String alt;
  final List<Widget> orta;
  final List<Widget> sag;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(baslik, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
            if (alt.isNotEmpty) Text(alt, style: const TextStyle(color: MR.soluk, fontSize: 13)),
          ],
        ),
        const SizedBox(width: 28),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [for (final w in orta) Padding(padding: const EdgeInsets.only(right: 8), child: w)]),
          ),
        ),
        for (final w in sag) Padding(padding: const EdgeInsets.only(left: 10), child: w),
      ],
    );
  }
}

/// İki ya da üç seçenekli bölümlü düğme (Liste / Kart / Harita gibi).
class Bolmeli extends StatelessWidget {
  const Bolmeli({super.key, required this.secenekler, required this.secili, required this.onSec});
  final List<String> secenekler;
  final int secili;
  final ValueChanged<int> onSec;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < secenekler.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => onSec(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: i == secili ? const Color(0xFF1B3A6B) : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  secenekler[i],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: i == secili ? FontWeight.w800 : FontWeight.w600,
                    color: i == secili ? Colors.white : MR.soluk,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Renkli baş harf yuvarlağı.
class Avatar extends StatelessWidget {
  const Avatar(this.ad, {super.key, this.boyut = 32, this.anahtar});
  final String ad;
  final double boyut;
  final Object? anahtar;

  @override
  Widget build(BuildContext context) => Container(
    width: boyut,
    height: boyut,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, gradient: renkGradyan(anahtar ?? ad)),
    child: Text(
      basHarfler(ad),
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: boyut * 0.36),
    ),
  );
}

/// Mülk için küçük renkli kare (fotoğraf yoksa).
class MulkKare extends StatelessWidget {
  const MulkKare(this.m, {super.key, this.boyut = 32});
  final Mulk m;
  final double boyut;
  @override
  Widget build(BuildContext context) => Container(
    width: boyut,
    height: boyut,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(boyut * 0.28),
      gradient: renkGradyan(m.id ?? m.baslik),
    ),
  );
}

/// Masaüstü giriş kutusu.
InputDecoration girisSusu({String? ipucu, String? sonEk, Widget? onSimge}) => InputDecoration(
  isDense: true,
  hintText: ipucu,
  suffixText: sonEk,
  prefixIcon: onSimge,
  hintStyle: const TextStyle(color: MR.soluk, fontSize: 13),
  filled: true,
  fillColor: Colors.white.withValues(alpha: 0.05),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0x1FFFFFFF)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: MR.altin),
  ),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
);

/// Küçük gri bilgi kutusu (etiket + değer).
class BilgiKutu extends StatelessWidget {
  const BilgiKutu(this.etiket, this.deger, {super.key});
  final String etiket, deger;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(10)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiket,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: MR.soluk),
        ),
        const SizedBox(height: 2),
        Text(
          deger,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
        ),
      ],
    ),
  );
}

/// Masaüstünde bir ekranı yeni sayfa olarak açar.
Future<T?> masaustuAc<T>(BuildContext context, Widget w) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => w));

/// Telefondaki alt sayfa formlarını masaüstünde ortada pencere olarak açar.
Future<T?> pencereAc<T>(BuildContext context, Widget w, {double genislik = 560}) => showDialog<T>(
  context: context,
  builder:
      (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(40),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: genislik, maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
          child: w,
        ),
      ),
);

/// İnce çizgi grafiği (sparkline).
class Kivrim extends StatelessWidget {
  const Kivrim(this.degerler, {super.key, this.renk = MR.yesil, this.yukseklik = 28});
  final List<double> degerler;
  final Color renk;
  final double yukseklik;
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: yukseklik, child: CustomPaint(painter: _KivrimRessam(degerler, renk), size: Size.infinite));
}

class _KivrimRessam extends CustomPainter {
  _KivrimRessam(this.d, this.renk);
  final List<double> d;
  final Color renk;
  @override
  void paint(Canvas c, Size s) {
    if (d.length < 2) return;
    final mn = d.reduce(math.min), mx = d.reduce(math.max);
    final ara = (mx - mn).abs() < 1e-9 ? 1.0 : mx - mn;
    final yol = Path();
    for (var i = 0; i < d.length; i++) {
      final x = s.width * i / (d.length - 1);
      final y = s.height - 2 - (s.height - 4) * (d[i] - mn) / ara;
      i == 0 ? yol.moveTo(x, y) : yol.lineTo(x, y);
    }
    c.drawPath(
      yol,
      Paint()
        ..color = renk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_KivrimRessam o) => o.d != d || o.renk != renk;
}

/// Aylık sütun grafiği: her sütunda alttaki (tahsil) ve üstteki (alacak) iki parça.
class SutunGrafik extends StatelessWidget {
  const SutunGrafik({
    super.key,
    required this.etiketler,
    required this.alt,
    this.ust,
    this.vurguSon = true,
    this.degerYaz = false,
  });
  final List<String> etiketler;
  final List<double> alt;
  final List<double>? ust;
  final bool vurguSon;
  final bool degerYaz;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, k) {
        final toplam = [for (var i = 0; i < alt.length; i++) alt[i] + (ust?[i] ?? 0)];
        final mx = toplam.isEmpty ? 1.0 : math.max(toplam.reduce(math.max), 1.0);
        final grafikH = math.max(k.maxHeight - 26 - (degerYaz ? 22 : 0), 10.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < alt.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (degerYaz && toplam[i] > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: FittedBox(
                            child: Text(
                              kisaTl(toplam[i]).replaceAll(' ₺', ''),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: vurguSon && i == alt.length - 1 ? MR.altin : const Color(0xFFB9C6DD),
                              ),
                            ),
                          ),
                        ),
                      if ((ust?[i] ?? 0) > 0)
                        Container(
                          height: grafikH * ust![i] / mx,
                          decoration: BoxDecoration(
                            color: const Color(0xFF5B3352),
                            borderRadius: BorderRadius.vertical(
                              top: const Radius.circular(6),
                              bottom: Radius.circular(alt[i] > 0 ? 0 : 6),
                            ),
                          ),
                        ),
                      if (alt[i] > 0)
                        Container(
                          height: grafikH * alt[i] / mx,
                          decoration: BoxDecoration(
                            gradient:
                                vurguSon && i == alt.length - 1
                                    ? const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [Color(0xFFFFE9A8), MR.altin, Color(0xFFB98A2C)],
                                    )
                                    : null,
                            color: vurguSon && i == alt.length - 1 ? null : const Color(0xFFA67C4F),
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular((ust?[i] ?? 0) > 0 ? 0 : 6),
                              bottom: const Radius.circular(3),
                            ),
                          ),
                        ),
                      if (toplam[i] <= 0) Container(height: 3, color: Colors.white.withValues(alpha: 0.08)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 16,
                        child: FittedBox(
                          child: Text(
                            etiketler[i],
                            style: TextStyle(
                              fontSize: 11.5,
                              color: vurguSon && i == alt.length - 1 ? MR.altin : MR.soluk,
                              fontWeight: vurguSon && i == alt.length - 1 ? FontWeight.w800 : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Çok serili çizgi grafiği (endeks gibi).
class CizgiSeri {
  const CizgiSeri(this.ad, this.degerler, this.renk, {this.kalin = false});
  final String ad;
  final List<double?> degerler;
  final Color renk;
  final bool kalin;
}

class CizgiGrafik extends StatelessWidget {
  const CizgiGrafik({super.key, required this.seriler, required this.etiketler});
  final List<CizgiSeri> seriler;
  final List<String> etiketler;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _CizgiRessam(seriler, etiketler), size: Size.infinite);
}

class _CizgiRessam extends CustomPainter {
  _CizgiRessam(this.seriler, this.etiketler);
  final List<CizgiSeri> seriler;
  final List<String> etiketler;

  void _yaz(Canvas c, String t, Offset o, {TextAlign hiza = TextAlign.left, Color renk = MR.soluk}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: Yazi.sans, fontSize: 11, color: renk)),
      textDirection: TextDirection.ltr,
      textAlign: hiza,
    )..layout();
    final dx = switch (hiza) {
      TextAlign.right => o.dx - tp.width,
      TextAlign.center => o.dx - tp.width / 2,
      _ => o.dx,
    };
    tp.paint(c, Offset(dx, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas c, Size s) {
    final tum = [
      for (final sr in seriler)
        for (final v in sr.degerler)
          if (v != null) v,
    ];
    if (tum.isEmpty || etiketler.length < 2) return;
    var mn = tum.reduce(math.min), mx = tum.reduce(math.max);
    final pay = (mx - mn) * 0.08 + 0.5;
    mn -= pay;
    mx += pay;
    const sol = 44.0, alt = 26.0, ust = 8.0;
    final g = s.width - sol - 8, h = s.height - alt - ust;
    final cizgi =
        Paint()
          ..color = Colors.white.withValues(alpha: 0.06)
          ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = mn + (mx - mn) * i / 4;
      final y = ust + h - h * i / 4;
      c.drawLine(Offset(sol, y), Offset(sol + g, y), cizgi);
      _yaz(c, L.sayi(v, 0), Offset(sol - 8, y), hiza: TextAlign.right);
    }
    final n = etiketler.length;
    final adim = (n / 12).ceil();
    for (var i = 0; i < n; i += adim) {
      _yaz(c, etiketler[i], Offset(sol + g * i / (n - 1), s.height - alt / 2), hiza: TextAlign.center);
    }
    for (final sr in seriler) {
      final yol = Path();
      var basladi = false;
      for (var i = 0; i < sr.degerler.length && i < n; i++) {
        final v = sr.degerler[i];
        if (v == null) continue;
        final o = Offset(sol + g * i / (n - 1), ust + h - h * (v - mn) / (mx - mn));
        basladi ? yol.lineTo(o.dx, o.dy) : yol.moveTo(o.dx, o.dy);
        basladi = true;
      }
      c.drawPath(
        yol,
        Paint()
          ..color = sr.renk
          ..style = PaintingStyle.stroke
          ..strokeWidth = sr.kalin ? 4 : 2.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_CizgiRessam o) => true;
}

/// Kısa ay adları (Oca, Şub…).
String ayKisa(int ay) => DateFormat('MMM', L.intlYerel).format(DateTime(2000, ay));

/// Dikey kaydırılabilir, kenar boşluksuz liste için yardımcı.
class Bosluk extends StatelessWidget {
  const Bosluk(this.metin, {super.key, this.ikon = Icons.inbox_outlined});
  final String metin;
  final IconData ikon;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, color: MR.etiket, size: 34),
          const SizedBox(height: 8),
          Text(metin, textAlign: TextAlign.center, style: const TextStyle(color: MR.soluk, fontSize: 13)),
        ],
      ),
    ),
  );
}
