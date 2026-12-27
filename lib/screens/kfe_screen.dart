import '../ulke.dart';
import '../l10n.dart';
import '../kesif.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ilce_bul.dart';
import '../app_state.dart';
import '../fiyat_konum.dart';
import '../kfe.dart';
import '../kfe_yukle.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart' show snack;
import 'fiyat_konum_karti.dart';
import 'portfolio_screen.dart' show MulkDetailScreen;


const _altin = Color(0xFFE9B94E);
const _altinAcik = Color(0xFFFFE9A8);
const _yesil = Color(0xFF2BC48A);
const _kirmiziAcik = Color(0xFFFF6B7F);
const _lacivertKoyu = Color(0xFF071530);

String _donem(KfeNokta n) => '${DateFormat('MMM', L.intlYerel).format(DateTime(2000, n.ay))} ${n.yil}';
String _sayi(double d) => L.sayi(d, 2);
String _yuzde(double? d) =>
    d == null ? '-' : '${d >= 0 ? '+' : ''}${L.t('ortak.yuzde', {'n': L.sayi(d, 1)})}';

/// Konut fiyat trendi: TCMB Konut Fiyat Endeksi (KFE).
class KfeScreen extends StatefulWidget {
  const KfeScreen({super.key});

  @override
  State<KfeScreen> createState() => _KfeScreenState();
}

class _KfeScreenState extends State<KfeScreen> {
  @override
  void initState() {
    super.initState();
    kesifAcildi(context, 'kfe');
  }

  late final Future<KfeVeri> _veri = kfeYukle();
  final _kaydirma = ScrollController();
  String _kod = 'TP.KFE.TR';
  String? _il; // aranıp seçilen il (varsa başlıkta gösterilir)

  @override
  void dispose() {
    _kaydirma.dispose();
    super.dispose();
  }

  void _sec(KfeSeri s, {String? il}) {
    setState(() {
      _kod = s.kod;
      _il = il;
    });
    if (_kaydirma.hasClients) {
      _kaydirma.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Renk.zemin,
      appBar: AppBar(title: Text(L.t('kfe.konut_fiyat_trendi'))),
      body: FutureBuilder<KfeVeri>(
        future: _veri,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(L.t('kfe.veri_okunamadi'), textAlign: TextAlign.center),
            ));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final v = snap.data!;
          final secili = v.seri(_kod) ?? v.turkiye;
          final bolgeler = v.bolgelerDegisimeGore(12);
          return ListView(
            controller: _kaydirma,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _Hero(key: ValueKey('${secili.kod}|$_il'), seri: secili, il: _il, turkiye: v.turkiye),
              const SizedBox(height: 14),
              _IlAra(
                onSec: (il, etiket) {
                  final s = v.ilSerisi(il);
                  if (s != null) _sec(s, il: etiket);
                },
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  children: [
                    for (final s in [v.turkiye, ...v.seriler.where((s) => s.kod != v.turkiye.kod)])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _Hap(
                          etiket: _kisa(s),
                          secili: s.kod == secili.kod,
                          onTap: () => _sec(s),
                        ),
                      ),
                  ],
                ),
              ),
              Bolum(L.t('kfe.yillik_artisa_gore_bolgeler')),
              _Siralama(
                bolgeler: bolgeler,
                seciliKod: secili.kod,
                onSec: (s) => _sec(s),
              ),
              Bolum(L.t('kfe.portfoyun_fiyat_konumu')),
              _PortfoyKiyas(v),
              const SizedBox(height: 12),
              Text(
                L.t('kfe.kaynak_notu', {'tarih': v.cekilme}),
                style: TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Çip etiketi: "İstanbul", "Edirne +2" (bölgede üç il var).
  static String _kisa(KfeSeri s) {
    if (s.bolge == null && s.iller.length > 1) return '${s.iller.first} +${s.iller.length - 1}';
    return s.gorunenAd;
  }
}

/// Üstteki koyu, ışıltılı ana kart: büyük endeks değeri, yıllık değişim, etkileşimli grafik.
class _Hero extends StatefulWidget {
  const _Hero({super.key, required this.seri, required this.turkiye, this.il});
  final KfeSeri seri;
  final KfeSeri turkiye;
  final String? il;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  static List<(String, int)> get _araliklar => [('1Y', 12), ('3Y', 36), ('6Y', 72), (L.t('kfe.tumu'), 100000)];
  int _aralik = 72;

  List<KfeNokta> get _noktalar {
    final n = widget.seri.noktalar;
    final adet = math.min(n.length, _aralik + 1);
    return n.sublist(n.length - adet);
  }

  /// Seçili bölge Türkiye geneli değilse, aynı dönemdeki Türkiye serisi kesikli çizgiyle karşılaştırılır.
  List<KfeNokta>? get _kiyas {
    if (widget.seri.kod == widget.turkiye.kod) return null;
    final secili = _noktalar;
    final tr = {for (final p in widget.turkiye.noktalar) p.ayNo: p};
    final liste = [for (final p in secili) tr[p.ayNo]];
    if (liste.any((p) => p == null)) return null;
    return [for (final p in liste) p!];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.seri;
    final yillik = s.degisim(12);
    final artis = (yillik ?? 0) >= 0;
    final baslik = widget.il ?? s.gorunenAd;
    // TCMB il/ilçe değil bölge düzeyinde yayımlar; hangi verinin gösterildiği açıkça yazılır.
    final bolge = s.iller.length > 1
        ? L.t('kfe.bolgesi', {'iller': s.iller.join(L.t('ortak.virgul'))})
        : (widget.il != null ? L.t('kfe.geneli', {'ad': s.gorunenAd}) : null);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_lacivertKoyu, Renk.lacivertDolgu, Renk.lacivertOrta],
        ),
        boxShadow: [
          BoxShadow(color: Renk.lacivert.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 12)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(children: [
        // Köşedeki altın ışıltı
        Positioned(
          right: -50,
          top: -60,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [_altin.withValues(alpha: 0.28), _altin.withValues(alpha: 0)]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: _altin,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: _altin, blurRadius: 8)],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(baslik,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                  ]),
                  if (bolge != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3, left: 16),
                      child: Text(bolge,
                          maxLines: 2,
                          style: const TextStyle(color: Colors.white60, fontSize: 11, height: 1.3)),
                    ),
                ]),
              ),
              const SizedBox(width: 8),
              _YillikRozet(yillik, artis),
            ]),
            const SizedBox(height: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: s.son!.deger),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, d, __) => ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  colors: [Colors.white, _altinAcik],
                ).createShader(r),
                blendMode: BlendMode.srcIn,
                child: Text(Ulke.ispanya ? '${Ulke.para(d)}/m²' : _sayi(d),
                    style: Yazi.fiyat.copyWith(fontSize: 46, color: Colors.white, letterSpacing: -0.5)),
              ),
            ),
            Text(L.t('kfe.endeks_degeri', {'donem': _donem(s.son!)}),
                style: const TextStyle(color: Colors.white60, fontSize: 12)),
            const SizedBox(height: 14),
            SizedBox(height: 190, child: _Grafik(noktalar: _noktalar, kiyas: _kiyas)),
            if (_kiyas != null)
              Padding(
                padding: EdgeInsets.only(top: 6),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _Efsane(Color(0xFFE9B94E), false, L.t('kfe.secili_bolge')),
                  SizedBox(width: 16),
                  _Efsane(Colors.white70, true, L.t('kfe.turkiye_geneli')),
                ]),
              ),
            // İspanya serisi yıllık: kısa aralıklar ve aylık değişim yok.
            if (!Ulke.ispanya) const SizedBox(height: 10),
            if (!Ulke.ispanya) Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final a in _araliklar)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _AralikDugmesi(
                    etiket: a.$1,
                    secili: a.$2 == _aralik,
                    onTap: () => setState(() => _aralik = a.$2),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              if (Ulke.ispanya) ...[
                _Degisim(L.t('kfe.yillik'), s.degisim(12)),
                const SizedBox(width: 8),
                _Degisim(L.t('ulke.uc_yillik'), s.degisim(36)),
                const SizedBox(width: 8),
                _Degisim(L.t('ulke.bes_yillik'), s.degisim(60)),
              ] else ...[
                _Degisim(L.t('kfe.aylik'), s.degisim(1)),
                const SizedBox(width: 8),
                _Degisim(L.t('kfe.3_aylik'), s.degisim(3)),
                const SizedBox(width: 8),
                _Degisim(L.t('kfe.yillik'), s.degisim(12)),
              ],
            ]),
          ]),
        ),
      ]),
      ),
    );
  }
}

class _Efsane extends StatelessWidget {
  const _Efsane(this.renk, this.kesikli, this.metin);
  final Color renk;
  final bool kesikli;
  final String metin;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 22,
          height: 3,
          child: CustomPaint(painter: _EfsaneCizgi(renk, kesikli)),
        ),
        const SizedBox(width: 6),
        Text(metin, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ]);
}

class _EfsaneCizgi extends CustomPainter {
  const _EfsaneCizgi(this.renk, this.kesikli);
  final Color renk;
  final bool kesikli;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = renk..strokeWidth = 2.4..strokeCap = StrokeCap.round;
    if (!kesikli) {
      c.drawLine(Offset(0, s.height / 2), Offset(s.width, s.height / 2), p);
      return;
    }
    for (var x = 0.0; x < s.width; x += 7) {
      c.drawLine(Offset(x, s.height / 2), Offset(math.min(x + 4, s.width), s.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(covariant _EfsaneCizgi o) => o.renk != renk || o.kesikli != kesikli;
}

class _YillikRozet extends StatelessWidget {
  const _YillikRozet(this.deger, this.artis);
  final double? deger;
  final bool artis;

  @override
  Widget build(BuildContext context) {
    final renk = artis ? _yesil : _kirmiziAcik;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: renk.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: renk.withValues(alpha: 0.55)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(artis ? Icons.trending_up : Icons.trending_down, size: 17, color: renk),
        const SizedBox(width: 5),
        Text(L.t('kfe.yillik_yuzde', {'deger': _yuzde(deger)}),
            style: TextStyle(color: renk, fontWeight: FontWeight.w800, fontSize: 13)),
      ]),
    );
  }
}

class _AralikDugmesi extends StatelessWidget {
  const _AralikDugmesi({required this.etiket, required this.secili, required this.onTap});
  final String etiket;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: secili ? _altin : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(etiket,
              style: TextStyle(
                  color: secili ? _lacivertKoyu : Colors.white70,
                  fontWeight: FontWeight.w800,
                  fontSize: 12)),
        ),
      );
}

class _Degisim extends StatelessWidget {
  const _Degisim(this.etiket, this.deger);
  final String etiket;
  final double? deger;

  @override
  Widget build(BuildContext context) {
    final yok = deger == null;
    final artis = (deger ?? 0) >= 0;
    final renk = yok ? Colors.white60 : (artis ? _yesil : _kirmiziAcik);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(etiket, style: const TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 3),
          Row(children: [
            if (!yok) Icon(artis ? Icons.arrow_upward : Icons.arrow_downward, size: 13, color: renk),
            if (!yok) const SizedBox(width: 2),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_yuzde(deger),
                    style: TextStyle(color: renk, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Çizilerek açılan, parmakla gezilebilen çizgi grafik.
class _Grafik extends StatefulWidget {
  const _Grafik({required this.noktalar, this.kiyas});
  final List<KfeNokta> noktalar;
  final List<KfeNokta>? kiyas;

  @override
  State<_Grafik> createState() => _GrafikState();
}

class _GrafikState extends State<_Grafik> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  int? _secili;

  @override
  void didUpdateWidget(covariant _Grafik old) {
    super.didUpdateWidget(old);
    if (old.noktalar.length != widget.noktalar.length) {
      _secili = null;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _dokun(double x, double genislik) {
    final n = widget.noktalar.length;
    if (n < 2 || genislik <= 0) return;
    final i = ((x / genislik) * (n - 1)).round().clamp(0, n - 1);
    if (i != _secili) setState(() => _secili = i);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, k) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _dokun(d.localPosition.dx, k.maxWidth),
        onHorizontalDragStart: (d) => _dokun(d.localPosition.dx, k.maxWidth),
        onHorizontalDragUpdate: (d) => _dokun(d.localPosition.dx, k.maxWidth),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(
            size: Size.infinite,
            painter: _Cizgi(widget.noktalar, Curves.easeOutCubic.transform(_c.value), _secili, widget.kiyas),
          ),
        ),
      );
    });
  }
}

class _Cizgi extends CustomPainter {
  _Cizgi(this.n, this.ilerleme, this.secili, [this.kiyas]);
  final List<KfeNokta>? kiyas;
  final List<KfeNokta> n;
  final double ilerleme;
  final int? secili;

  static const _sol = 6.0, _sag = 10.0, _ust = 30.0, _alt = 22.0;

  TextPainter _yazi(String t, Color renk, double boyut, {FontWeight w = FontWeight.w400}) =>
      TextPainter(
        text: TextSpan(text: t, style: TextStyle(color: renk, fontSize: boyut, fontWeight: w)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas c, Size s) {
    if (n.length < 2) return;
    var lo = n.first.deger, hi = n.first.deger;
    // Karşılaştırma varsa iki çizgi aynı ölçekte çizilir ki fark gözle görülsün.
    for (final p in [...n, ...?kiyas]) {
      if (p.deger < lo) lo = p.deger;
      if (p.deger > hi) hi = p.deger;
    }
    final fark = (hi - lo) == 0 ? 1.0 : hi - lo;
    final w = s.width - _sol - _sag, h = s.height - _ust - _alt;
    Offset nokta(int i) =>
        Offset(_sol + w * i / (n.length - 1), _ust + h * (1 - (n[i].deger - lo) / fark));

    // Izgara ve değer etiketleri
    final izgara = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = _ust + h * i / 3;
      c.drawLine(Offset(_sol, y), Offset(s.width - _sag, y), izgara);
      final deger = hi - fark * i / 3;
      final tp = _yazi(deger.toStringAsFixed(0), Colors.white38, 9);
      tp.paint(c, Offset(_sol + 2, y - tp.height - 1));
    }
    // Tarih etiketleri
    for (final i in {0, (n.length - 1) ~/ 2, n.length - 1}) {
      final tp = _yazi(_donem(n[i]), Colors.white54, 10);
      final x = nokta(i).dx;
      final sol = i == 0 ? _sol : (i == n.length - 1 ? s.width - _sag - tp.width : x - tp.width / 2);
      tp.paint(c, Offset(sol, s.height - tp.height - 2));
    }

    // Çizilen kısım: ilerlemeye göre soldan sağa açılır
    final gorunen = (n.length - 1) * ilerleme;
    final tam = gorunen.floor().clamp(0, n.length - 1);
    final yol = Path()..moveTo(nokta(0).dx, nokta(0).dy);
    for (var i = 1; i <= tam; i++) {
      final o = nokta(i);
      yol.lineTo(o.dx, o.dy);
    }
    Offset uc = nokta(tam);
    if (tam < n.length - 1) {
      final a = nokta(tam), b = nokta(tam + 1), t = gorunen - tam;
      uc = Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t);
      yol.lineTo(uc.dx, uc.dy);
    }

    // Türkiye geneli: kesikli beyaz çizgi (seçili bölge Türkiye değilse)
    final kv = kiyas;
    if (kv != null && kv.length == n.length) {
      final kp = Path();
      for (var i = 0; i <= tam; i++) {
        final o = Offset(_sol + w * i / (n.length - 1), _ust + h * (1 - (kv[i].deger - lo) / fark));
        i == 0 ? kp.moveTo(o.dx, o.dy) : kp.lineTo(o.dx, o.dy);
      }
      final dash = Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      for (final m in kp.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 8) {
          c.drawPath(m.extractPath(d, math.min(d + 4, m.length)), dash);
        }
      }
    }

    // Alan dolgusu
    final alan = Path.from(yol)
      ..lineTo(uc.dx, _ust + h)
      ..lineTo(nokta(0).dx, _ust + h)
      ..close();
    c.drawPath(
      alan,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_altin.withValues(alpha: 0.40), _altin.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, _ust, s.width, h)),
    );
    // Parlayan çizgi (altta geniş bulanık, üstte keskin)
    c.drawPath(
      yol,
      Paint()
        ..color = _altin.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    c.drawPath(
      yol,
      Paint()
        ..shader = const LinearGradient(colors: [_altinAcik, _altin, Colors.white])
            .createShader(Rect.fromLTWH(0, 0, s.width, s.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Uç nokta ışıltısı
    c.drawCircle(uc, 11, Paint()..color = _altin.withValues(alpha: 0.28));
    c.drawCircle(uc, 5.5, Paint()..color = Colors.white);
    c.drawCircle(uc, 3.2, Paint()..color = _altin);

    // Parmakla seçilen nokta
    if (secili != null && secili! < n.length) {
      final o = nokta(secili!);
      c.drawLine(Offset(o.dx, _ust - 6), Offset(o.dx, _ust + h),
          Paint()..color = Colors.white.withValues(alpha: 0.45)..strokeWidth = 1.2);
      c.drawCircle(o, 8, Paint()..color = Colors.white.withValues(alpha: 0.25));
      c.drawCircle(o, 4.5, Paint()..color = Colors.white);
      final kvs = kiyas;
      final tr = (kvs != null && secili! < kvs.length) ? '   TR ${_sayi(kvs[secili!].deger)}' : '';
      final t1 = _yazi('${_donem(n[secili!])}  ·  ${_sayi(n[secili!].deger)}$tr', _lacivertKoyu, 11,
          w: FontWeight.w800);
      final kutuW = t1.width + 18, kutuH = t1.height + 10;
      final x = (o.dx - kutuW / 2).clamp(2.0, s.width - kutuW - 2);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, kutuW, kutuH), const Radius.circular(10));
      c.drawRRect(r, Paint()..color = _altinAcik);
      t1.paint(c, Offset(x + 9, 5));
    }
  }

  @override
  bool shouldRepaint(covariant _Cizgi o) =>
      o.ilerleme != ilerleme || o.secili != secili || o.n != n || o.kiyas != kiyas;
}

class _Hap extends StatelessWidget {
  const _Hap({required this.etiket, required this.secili, required this.onTap});
  final String etiket;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: secili ? Renk.lacivertDolgu : Renk.yuzey,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: secili ? _altin : Renk.cizgi, width: secili ? 1.6 : 1),
            boxShadow: secili
                ? [BoxShadow(color: Renk.lacivert.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 4))]
                : null,
          ),
          child: Text(etiket,
              style: TextStyle(
                  color: secili ? Colors.white : Renk.lacivert,
                  fontWeight: FontWeight.w700,
                  fontSize: 13)),
        ),
      );
}

/// İl ve ilçe arama: "Bodrum" yazınca "Bodrum, Muğla" önerilir, seçince Muğla'nın bağlı olduğu
/// bölgenin trendi açılır. Liste çevrimdışı ilçe verisinden (81 il, 973 ilçe) gelir.
class _IlAra extends StatefulWidget {
  const _IlAra({required this.onSec});
  final void Function(String il, String etiket) onSec;

  @override
  State<_IlAra> createState() => _IlAraState();
}

class _IlAraState extends State<_IlAra> {
  IlceVeri? _veri;

  @override
  void initState() {
    super.initState();
    ilceYukle().then((v) {
      if (mounted) setState(() => _veri = v);
    }).catchError((Object _) {
      // Arama çalışmazsa bölge çipleri yine kullanılabilir.
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, k) {
      return RawAutocomplete<YerSonuc>(
        displayStringForOption: (y) => y.metin,
        optionsBuilder: (v) => _veri?.ara(v.text, sinir: 7) ?? const <YerSonuc>[],
        onSelected: (y) => widget.onSec(y.il, y.metin),
        fieldViewBuilder: (context, c, focus, _) {
          // Büyüteç ve klavyedeki "ara" tuşu: yazılana en uygun ilk sonucu açar.
          void ara() {
            final r = _veri?.ara(c.text, sinir: 1) ?? const <YerSonuc>[];
            if (r.isEmpty) {
              snack(context, c.text.trim().isEmpty ? L.t('kfe.bir_il_veya_ilce_yazin') : L.t('kfe.eslesen_il_veya_ilce_bulunamadi'));
              return;
            }
            c.text = r.first.metin;
            focus.unfocus();
            widget.onSec(r.first.il, r.first.metin);
          }

          return Material(
            elevation: 2,
            shadowColor: Renk.lacivert.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(16),
            color: Renk.yuzey,
            child: TextField(
              controller: c,
              focusNode: focus,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => ara(),
              decoration: InputDecoration(
                hintText: L.t('kfe.il_veya_ilce_ara_or'),
                prefixIcon: IconButton(
                  tooltip: L.t('kfe.ara'),
                  icon: Icon(Icons.search, color: Renk.lacivert),
                  onPressed: ara,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          );
        },
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: k.maxWidth,
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final y in options)
                    ListTile(
                      dense: true,
                      leading: Icon(y.ilMi ? Icons.location_city : Icons.place_outlined,
                          size: 20, color: Renk.lacivert),
                      title: Text(y.ad),
                      subtitle: Text(y.ilMi ? L.t('kfe.il') : y.il),
                      onTap: () => onSelected(y),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Yıllık artışa göre sıralı bölgeler: dolan çubuklarla.
class _Siralama extends StatelessWidget {
  const _Siralama({required this.bolgeler, required this.seciliKod, required this.onSec});
  final List<KfeSeri> bolgeler;
  final String seciliKod;
  final ValueChanged<KfeSeri> onSec;

  @override
  Widget build(BuildContext context) {
    if (bolgeler.isEmpty) return const SizedBox.shrink();
    final enCok = bolgeler.map((s) => s.degisim(12)!.abs()).reduce(math.max);
    return Kart(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Column(children: [
        for (var i = 0; i < bolgeler.length; i++)
          _SiraSatiri(
            sira: i + 1,
            seri: bolgeler[i],
            oran: enCok == 0 ? 0 : bolgeler[i].degisim(12)!.abs() / enCok,
            secili: bolgeler[i].kod == seciliKod,
            onTap: () => onSec(bolgeler[i]),
          ),
      ]),
    );
  }
}

class _SiraSatiri extends StatelessWidget {
  const _SiraSatiri(
      {required this.sira, required this.seri, required this.oran, required this.secili, required this.onTap});
  final int sira;
  final KfeSeri seri;
  final double oran;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = seri.degisim(12)!;
    final artis = d >= 0;
    final renk = artis ? _yesil : Renk.kirmizi;
    final ad = seri.bolge == null && seri.iller.length > 1 ? '${seri.iller.first} +${seri.iller.length - 1}' : seri.gorunenAd;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: secili ? Renk.lacivertAcik : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: secili ? _altin : Colors.transparent),
        ),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sira <= 3 ? _altin : Renk.notrAcik,
            ),
            child: Text('$sira',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: sira <= 3 ? _lacivertKoyu : Renk.soluk)),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 118,
            child: Text(ad, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: oran.clamp(0.04, 1.0)),
              duration: Duration(milliseconds: 600 + sira * 50),
              curve: Curves.easeOutCubic,
              builder: (_, o, __) => Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: o,
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(colors: [renk.withValues(alpha: 0.35), renk]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 62,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(_yuzde(d),
                  maxLines: 1,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: renk)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Aktif ilanların, bölge emsallerine göre fiyat konumu.
class _PortfoyKiyas extends StatelessWidget {
  const _PortfoyKiyas(this.v);
  final KfeVeri v;

  @override
  Widget build(BuildContext context) {
    final mulkler = context.watch<AppState>().mulkler;
    final satirlar = <({Mulk m, FiyatKonum k})>[
      for (final m in mulkler.where((m) => !m.kapandi && m.durum == 'aktif'))
        (m: m, k: hesapla(m, mulkler, v)),
    ];
    // Sapması hesaplananlar büyükten küçüğe; hesaplanamayanlar sonda.
    satirlar.sort((a, b) {
      if (a.k.sapma == null && b.k.sapma == null) return 0;
      if (a.k.sapma == null) return 1;
      if (b.k.sapma == null) return -1;
      return b.k.sapma!.compareTo(a.k.sapma!);
    });
    if (satirlar.isEmpty) {
      return Text(L.t('kfe.aktif_ilan_yok'), style: TextStyle(color: Renk.soluk));
    }
    return Column(children: [
      for (final r in satirlar)
        Kart(
          margin: const EdgeInsets.only(bottom: 8),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => MulkDetailScreen(id: r.m.id!))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(r.m.baslik,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              if (r.k.sapma != null)
                Text(_yuzde(r.k.sapma! * 100),
                    style: TextStyle(fontWeight: FontWeight.w800, color: Renk.lacivert)),
            ]),
            const SizedBox(height: 2),
            Text(
                r.k.seviye != null
                    ? L.t('kfe.seviye_emsal', {'seviye': seviyeAdi(r.k.seviye!), 'n': r.k.emsalSayisi, 'bolge': r.k.bolgeAdi})
                    : (r.k.neden ?? ''),
                style: TextStyle(color: Renk.soluk, fontSize: 12, height: 1.3)),
            if (r.k.sapma != null) KonumSkalasi(r.k.sapma!),
          ]),
        ),
    ]);
  }
}
