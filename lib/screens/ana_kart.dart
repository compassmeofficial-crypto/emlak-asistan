import '../l10n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../models.dart';
import '../theme.dart';
import 'gokyuzu.dart';

const _altinAcik = Color(0xFFFBE9B0);
const _altin = Color(0xFFD8AE55);

/// Web demosunda `?saat=13` ile gündüz/gece görünümü denenebilir; telefonda hep gerçek saat.
DateTime _varsayilanSimdi() {
  final n = DateTime.now();
  if (kIsWeb) {
    final h = int.tryParse(Uri.base.queryParameters['saat'] ?? '');
    if (h != null && h >= 0 && h < 24) return DateTime(n.year, n.month, n.day, h, n.minute, n.second);
  }
  return n;
}

/// Bugün ekranının üstündeki karşılama kartı: selam, canlı saat (saniyeli),
/// tarih ve sıradaki randevu. Saat yalnızca ekran açıkken, her saniye yenilenir.
class AnaKart extends StatefulWidget {
  const AnaKart({
    super.key,
    required this.ad,
    required this.selam,
    this.siradaki,
    this.siradakiMusteri,
    this.onProfil,
    this.onSiradaki,
    this.profilAnahtari,
    this.simdi = _varsayilanSimdi,
  });

  final String ad;
  final String selam;
  final Randevu? siradaki;
  final String? siradakiMusteri;
  final VoidCallback? onProfil;
  final VoidCallback? onSiradaki;

  /// Rehberli turun profil düğmesini bulması için.
  final GlobalKey? profilAnahtari;

  /// Testte sahte saat verebilmek için.
  final DateTime Function() simdi;

  @override
  State<AnaKart> createState() => _AnaKartState();
}

class _AnaKartState extends State<AnaKart> with SingleTickerProviderStateMixin {
  Timer? _t;
  late final AnimationController _zaman =
      AnimationController(vsync: this, duration: const Duration(seconds: 120));
  late DateTime _now = widget.simdi();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = widget.simdi());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sistem "animasyonları azalt" açıksa gökyüzü sabit kalır.
    if (MediaQuery.of(context).disableAnimations) {
      _zaman.stop();
    } else if (!_zaman.isAnimating) {
      _zaman.repeat();
    }
  }

  @override
  void dispose() {
    _zaman.dispose();
    _t?.cancel();
    super.dispose();
  }

  String _siradakiMetin(Randevu r) {
    final saat = DateFormat('HH:mm').format(r.baslangic);
    final gun = DateTime(r.baslangic.year, r.baslangic.month, r.baslangic.day);
    final bugun = DateTime(_now.year, _now.month, _now.day);
    final fark = gun.difference(bugun).inDays;
    final ne = fark == 0
        ? L.t('ana_kart.bugun_saat', {'saat': saat})
        : (fark == 1 ? L.t('ana_kart.yarin_saat', {'saat': saat}) : '${DateFormat('d MMM', L.intlYerel).format(r.baslangic)} $saat');
    final devam = !r.baslangic.isAfter(_now);
    return '${devam ? L.t('ana_kart.simdi') : ne} · ${r.gorunenBaslik}'
        '${widget.siradakiMusteri == null ? '' : ' · ${widget.siradakiMusteri}'}';
  }

  @override
  Widget build(BuildContext context) {
    final hm = DateFormat('HH:mm').format(_now);
    final sn = DateFormat('ss').format(_now);
    final tarih = DateFormat('EEEE, d MMMM y', L.intlYerel).format(_now);
    final ad = widget.ad.isEmpty ? L.t('ana_kart.hos_geldiniz') : widget.ad;
    final r = widget.siradaki;
    final faz = GunesZamani.faz(_now);
    final ikinci = Color.lerp(const Color(0xFFB9C6DD), Colors.white, faz)!;
    const golge = [Shadow(color: Color(0x88000000), blurRadius: 6)];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _altin.withValues(alpha: 0.35)),
        boxShadow: const [BoxShadow(color: Color(0x330B1F3A), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: GokyuzuPainter(
                  faz: faz,
                  zaman: _zaman,
                  hareketli: !MediaQuery.of(context).disableAnimations,
                ),
              ),
            ),
          ),
          Positioned(
            right: kEmblemSagBosluk - kEmblemGenislik / 2,
            top: kEmblemMerkezY - kEmblemYukseklik / 2,
            width: kEmblemGenislik,
            height: kEmblemYukseklik,
            child: IgnorePointer(child: _ParlakEmblem(zaman: _zaman)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
            child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profil düğmesi selamın soluna alındı: sağ üstteki güneş/emblem animasyonuyla çakışmasın.
              if (widget.onProfil != null) ...[
                IconButton(
                  key: widget.profilAnahtari,
                  tooltip: L.t('ana_kart.profil'),
                  onPressed: widget.onProfil,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.10),
                    foregroundColor: _altinAcik,
                  ),
                  icon: const Icon(Icons.person_outline),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.selam,
                        style: TextStyle(color: ikinci, fontSize: 14, shadows: golge)),
                    const SizedBox(height: 2),
                    Text(ad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: Yazi.serif,
                            fontWeight: FontWeight.w700,
                            fontSize: 24,
                            color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Güneş ve emblem fiziksel olarak sağda durur; sağdan sola dillerde de saat solda kalır.
          // Rakamlar her dilde soldan sağa okunur (Arapça/Farsça'da ":41" ters dönmesin).
          Align(
            alignment: Alignment.centerLeft,
            child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(hm,
                  key: const ValueKey('saat-dk'),
                  style: const TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 44,
                      height: 1,
                      color: Colors.white)),
              const SizedBox(width: 6),
              Text(':$sn',
                  key: const ValueKey('saat-sn'),
                  style: TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 22,
                      height: 1,
                      color: Color.lerp(_altin, const Color(0xFFFFEFB8), faz))),
            ],
          ),
          ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 28, height: 2, color: _altin),
              const SizedBox(width: 10),
              Expanded(
                // Dar ekranda tarih ikinci satıra düşmesin: sığmazsa küçülür.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    tarih.isEmpty ? tarih : tarih[0].toUpperCase() + tarih.substring(1),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: ikinci, fontSize: 14, letterSpacing: 0.3, shadows: golge),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onSiradaki,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(r?.turBilgi.simge ?? Icons.event_available_outlined,
                      color: _altinAcik, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      r == null ? L.t('ana_kart.randevu_yok') : _siradakiMetin(r),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: ikinci),
                ],
              ),
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}

/// Güneş/ay yerine duran altın emblem. Altı saniyede bir üzerinden ışık geçer ve halkanın
/// üst köşesinde küçük bir parıltı yanıp söner. "Animasyonları azalt" açıksa durağandır.
class _ParlakEmblem extends StatelessWidget {
  const _ParlakEmblem({required this.zaman});
  final Animation<double> zaman;

  static const _periyot = 6.0; // sn
  static const _halkaOrani = 0.329; // halka yarıçapı / emblem genişliği

  @override
  Widget build(BuildContext context) {
    final resim = Image.asset('assets/logo/amblem_ikon.png',
        key: const ValueKey('ana-kart-emblem'),
        fit: BoxFit.fill,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true);
    return Semantics(
      label: 'Compass Pro',
      child: AnimatedBuilder(
        animation: zaman,
        builder: (context, _) {
          final f = (zaman.value * 120 % _periyot) / _periyot; // 0..1
          final tara = f < 0.22 ? f / 0.22 : 0.0; // ışık geçişi
          final parilti = f > 0.14 && f < 0.46 ? math.sin((f - 0.14) / 0.32 * math.pi) : 0.0;
          Widget e = resim;
          if (tara > 0) {
            final c = tara * 1.4 - 0.2;
            double k(double v) => v.clamp(0.0, 1.0);
            e = ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: const [Color(0x00FFFFFF), Color(0xA6FFFFFF), Color(0x00FFFFFF)],
                stops: [k(c - 0.13), k(c), k(c + 0.13)],
              ).createShader(r),
              child: resim,
            );
          }
          return CustomPaint(
            foregroundPainter: _IsiltiPainter(parilti),
            child: e,
          );
        },
      ),
    );
  }
}

class _IsiltiPainter extends CustomPainter {
  _IsiltiPainter(this.s);
  final double s; // 0..1 parıltı şiddeti

  @override
  void paint(Canvas canvas, Size size) {
    if (s <= 0.01) return;
    // Halkanın sağ üstü (yaklaşık -50 derece).
    final r = size.width * _ParlakEmblem._halkaOrani;
    final m = Offset(size.width / 2 + r * math.cos(-0.87), size.height / 2 + r * math.sin(-0.87));
    final o = size.width / 80; // parıltı emblem boyuyla orantılı
    final u = 11.0 * s * o, k = 1.5 * s * o;
    final yol = Path()
      ..moveTo(m.dx, m.dy - u)
      ..quadraticBezierTo(m.dx + k, m.dy - k, m.dx + u, m.dy)
      ..quadraticBezierTo(m.dx + k, m.dy + k, m.dx, m.dy + u)
      ..quadraticBezierTo(m.dx - k, m.dy + k, m.dx - u, m.dy)
      ..quadraticBezierTo(m.dx - k, m.dy - k, m.dx, m.dy - u)
      ..close();
    canvas.drawCircle(
      m,
      8 * s,
      Paint()
        ..shader = RadialGradient(colors: [
          Colors.white.withValues(alpha: 0.75 * s),
          const Color(0x00FFFFFF),
        ]).createShader(Rect.fromCircle(center: m, radius: 8 * s)),
    );
    canvas.drawPath(yol, Paint()..color = Colors.white.withValues(alpha: (0.95 * s).clamp(0.0, 1.0)));
  }

  @override
  bool shouldRepaint(_IsiltiPainter old) => old.s != s;
}
