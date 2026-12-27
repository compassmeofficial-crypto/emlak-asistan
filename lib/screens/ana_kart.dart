import '../ulke.dart';
import '../l10n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:intl/intl.dart' hide TextDirection;

import '../doviz.dart';
import '../theme.dart';
import '../widgets.dart' show openUri;
import '../profil_resmi.dart';
import 'gokyuzu.dart';

const _altinAcik = Color(0xFFFBE9B0);
const _altin = Color(0xFFD8AE55);

/// Selam ve tarih satırlarının sağında amblem için bırakılan boşluk.
const double _amblemPayi = kEmblemSagBosluk + kEmblemGenislik / 2 - 14 - 6;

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
/// tarih ve kayan anlık döviz paneli. Saat yalnızca ekran açıkken, her saniye yenilenir.
class AnaKart extends StatefulWidget {
  const AnaKart({
    super.key,
    required this.ad,
    required this.selam,
    this.onProfil,
    this.profilAnahtari,
    this.profilFoto = '',
    this.pro = false,
    this.kurPaneli = true,
    this.simdi = _varsayilanSimdi,
  });

  final String ad;
  final String selam;
  final VoidCallback? onProfil;

  /// Profil resminin dosya adı; boşsa simge gösterilir.
  final String profilFoto;
  final bool pro;

  /// Modül kapalıysa kayan kur paneli ve dipnotu gösterilmez.
  final bool kurPaneli;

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

  static const _adStili =
      TextStyle(fontFamily: Yazi.serif, fontWeight: FontWeight.w700, fontSize: 24, color: Colors.white);

  @override
  Widget build(BuildContext context) {
    final hm = DateFormat('HH:mm').format(_now);
    final sn = DateFormat('ss').format(_now);
    final tarih = DateFormat('EEEE, d MMMM y', L.intlYerel).format(_now);
    final ad = widget.ad.isEmpty ? L.t('ana_kart.hos_geldiniz') : widget.ad;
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
            // Amblem fiziksel olarak sağda durur; sağdan sola dillerde de (Arapça, Farsça) yazılar solda
            // kalır ve amblemin altına taşmaz.
            child: Column(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: _amblemPayi),
            child: Row(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Profil resmi (altın çerçeveli) selamın solunda; yazılar sağında kalır, resmi örtmez.
              if (widget.onProfil != null) ...[
                Tooltip(
                  key: widget.profilAnahtari,
                  message: L.t('ana_kart.profil'),
                  child: GestureDetector(
                    onTap: widget.onProfil,
                    // Basılı tutunca resim büyük açılır.
                    onLongPress: widget.profilFoto.isEmpty ? null : () => profilResmiBuyut(context, widget.profilFoto),
                    child: ProfilResmi(ad: widget.profilFoto, boyut: 80, pro: widget.pro),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.selam,
                        style: TextStyle(color: ikinci, fontSize: 14, shadows: golge)),
                    const SizedBox(height: 2),
                    // Büyük profil resminin yanında ad sığmazsa kayan yazı olur.
                    // Ad girilmemişse kısa karşılama yazısı kaymaz; sığacak kadar küçülür.
                    if (widget.ad.isEmpty)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(ad, maxLines: 1, style: _adStili),
                      )
                    else
                      KayanYazi(ad, stil: _adStili),
                  ],
                ),
              ),
            ],
          ),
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
          Padding(
            padding: const EdgeInsets.only(right: _amblemPayi),
            child: Row(
            textDirection: TextDirection.ltr,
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
          ),
          const SizedBox(height: 14),
          if (widget.kurPaneli) ...[
          const KurPaneli(),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              L.t('doviz.panel_notu'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: _altin,
                  fontSize: 10,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(color: Color(0xCC000000), blurRadius: 4)]),
            ),
          ),
          ],
        ],
      ),
          ),
        ],
      ),
    );
  }
}

/// Ana karttaki kayan döviz paneli: kurlar sağdan girip solda kaybolur. Her tur başında kurlar
/// yeniden çekilir, böylece her turda güncel değer akar. "Animasyonları azalt" açıksa akmaz.
class KurPaneli extends StatefulWidget {
  const KurPaneli({super.key});

  @override
  State<KurPaneli> createState() => _KurPaneliState();
}

class _KurPaneliState extends State<KurPaneli> with SingleTickerProviderStateMixin {
  static const _hiz = 50.0; // piksel/saniye
  final _kaydirma = ScrollController();
  late final Ticker _ticker = createTicker(_akit);
  Duration _onceki = Duration.zero;

  int _sonTur = 0;
  Duration _sonDeneme = Duration.zero;

  void _akit(Duration t) {
    final dt = (t - _onceki).inMicroseconds / 1e6;
    _onceki = t;
    // Kur hiç yoksa beş saniyede bir yeniden denenir.
    if (Doviz.kurlar.isEmpty && t - _sonDeneme > const Duration(seconds: 5)) {
      _sonDeneme = t;
      Doviz.yenile();
    }
    if (_kaydirma.hasClients) _kaydirma.jumpTo(_kaydirma.offset + _hiz * dt);
  }

  /// Hapların yeni bir turu ekrana girmek üzereyken kurlar yenilenir.
  void _turBasi(int i) {
    if (i <= _sonTur) return;
    _sonTur = i;
    Future.microtask(Doviz.yenile);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _onceki = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _kaydirma.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const kalin = TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600);
    // Dokununca kurların alındığı kaynak sitesi açılır.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openUri(context, Uri.parse(Doviz.kaynakSitesi)),
      child: Container(
      height: 44,
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        // Arka plan her zaman koyu lacivert: gündüz gökyüzünde de renkli haplar okunur.
        color: const Color(0xE60B1F3A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _altin.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.currency_exchange_rounded, color: _altinAcik, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => ValueListenableBuilder<int>(
                valueListenable: Doviz.surum,
                builder: (context, _, __) {
                  final k = Doviz.kurlar;
                  final f = NumberFormat(Para.euro ? '#,##0.0000' : '#,##0.00', L.intlYerel);
                  final birimler = [for (final b in Doviz.panel) if (k[b] != null) b];
                  return ShaderMask(
                    // Kenarlarda yazı yumuşakça kaybolsun.
                    shaderCallback: (r) => const LinearGradient(
                      colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                      stops: [0, 0.06, 0.94, 1],
                    ).createShader(r),
                    blendMode: BlendMode.dstIn,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: birimler.isEmpty
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(L.t(Doviz.internetYok ? 'doviz.internet_yok' : 'doviz.yukleniyor'), style: kalin),
                              ))
                          // Haplar art arda sonsuz akar; her tur başında kurlar yenilenir.
                          : ListView.builder(
                              controller: _kaydirma,
                              scrollDirection: Axis.horizontal,
                              physics: const NeverScrollableScrollPhysics(),
                              itemBuilder: (context, i) {
                                final b = birimler[i % birimler.length];
                                if (i > 0 && i % birimler.length == 0) _turBasi(i);
                                return Padding(
                                  // Üst-alt pay: hapın parıltısı kesilmesin.
                                  padding: const EdgeInsets.fromLTRB(0, 6, 12, 6),
                                  child: _KurCipi(
                                    kod: b,
                                    deger: f.format(k[b]!),
                                    yon: Doviz.yonler[b] ?? 0,
                                  ),
                                );
                              },
                            ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

/// Yanıp sönen yükseliş (yeşil ▲) ya da düşüş (kırmızı ▼) oku.
class YonOku extends StatefulWidget {
  const YonOku(this.yon, {super.key, this.boyut = 20});
  final int yon;
  final double boyut;

  @override
  State<YonOku> createState() => _YonOkuState();
}

class _YonOkuState extends State<YonOku> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _a.value = 1;
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.yon == 0) return const SizedBox.shrink();
    final r = widget.yon > 0 ? const Color(0xFF22C55E) : const Color(0xFFEF4444);
    return FadeTransition(
      opacity: Tween(begin: 0.25, end: 1.0).animate(_a),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: r.withValues(alpha: 0.6), blurRadius: 8)],
        ),
        child: Icon(widget.yon > 0 ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
            size: widget.boyut, color: r),
      ),
    );
  }
}

/// Kur ve altın hapı renkleri (kayan panel ve Piyasa sekmesi).
const kurRenkleri = {
  'USD': Color(0xFF34D399), // zümrüt
  'EUR': Color(0xFF60A5FA), // gök mavisi
  'GBP': Color(0xFFC084FC), // ametist
  'RUB': Color(0xFFFB7185), // mercan
  'TRY': Color(0xFFFACC15),
  'GRAM': Color(0xFFFACC15), // altın
  'CEYREK': Color(0xFFF59E0B), // kehribar
};

String kurEtiketi(String kod) => switch (kod) {
      'GRAM' => L.t('doviz.gram_altin'),
      'CEYREK' => L.t('doviz.ceyrek_altin'),
      _ => kod,
    };

/// Kayan paneldeki tek döviz: kendi renginde parlayan bir hap, simge dairesi, kod, değer ve
/// son turdan bu yana yön oku.
class _KurCipi extends StatelessWidget {
  const _KurCipi({required this.kod, required this.deger, required this.yon});
  final String kod, deger;
  final int yon; // 1 arttı, -1 azaldı, 0 değişmedi



  @override
  Widget build(BuildContext context) {
    final r = kurRenkleri[kod] ?? _altin;
    return Container(
      height: 32,
      padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(colors: [r.withValues(alpha: 0.32), r.withValues(alpha: 0.10)]),
        border: Border.all(color: r.withValues(alpha: 0.75)),
        boxShadow: [BoxShadow(color: r.withValues(alpha: 0.35), blurRadius: 10)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: r),
            child: Text(Doviz.simgeler[kod] ?? 'Au',
                style: const TextStyle(color: Color(0xFF0B1F3A), fontSize: 13, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 7),
          Text(kurEtiketi(kod),
              style: TextStyle(color: r, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          const SizedBox(width: 7),
          Text('$deger ${Para.simge}',
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
          if (yon != 0) ...[
            const SizedBox(width: 4),
            YonOku(yon),
          ],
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

/// Tek satırlık yazı: alana sığarsa durur, sığmazsa sürekli sola kayar (kayan yazı).
/// "Animasyonları azalt" açıksa kaymaz, sonu üç noktayla kesilir.
class KayanYazi extends StatefulWidget {
  const KayanYazi(this.metin, {super.key, required this.stil});
  final String metin;
  final TextStyle stil;

  @override
  State<KayanYazi> createState() => _KayanYaziState();
}

class _KayanYaziState extends State<KayanYazi> with SingleTickerProviderStateMixin {
  static const _bosluk = 48.0; // iki tekrar arası
  static const _hiz = 40.0; // piksel/saniye
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Ölçü, ekrandaki Text ile aynı stille alınır (varsayılan stil birleşir).
      final stil = DefaultTextStyle.of(context).style.merge(widget.stil);
      final tp = TextPainter(
        text: TextSpan(text: widget.metin, style: stil),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      if (tp.width <= c.maxWidth || MediaQuery.of(context).disableAnimations) {
        if (_c.isAnimating) _c.stop();
        return Text(widget.metin, maxLines: 1, overflow: TextOverflow.ellipsis, style: widget.stil);
      }
      final yol = tp.width + _bosluk;
      final sure = Duration(milliseconds: (yol / _hiz * 1000).round());
      if (_c.duration != sure || !_c.isAnimating) {
        _c.duration = sure;
        _c.repeat();
      }
      final yazi = Text(widget.metin, maxLines: 1, softWrap: false, style: widget.stil);
      return SizedBox(
        width: c.maxWidth,
        height: tp.height,
        // Yalnızca yanlardan kırpılır; Ş'nin noktası, g'nin kuyruğu kesilmesin.
        child: ClipRect(
          clipper: const _YatayKirpma(),
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) => Stack(clipBehavior: Clip.none, children: [
              Positioned(left: -_c.value * yol, top: 0, child: child!),
            ]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [yazi, const SizedBox(width: _bosluk), yazi]),
          ),
        ),
      );
    });
  }
}

class _YatayKirpma extends CustomClipper<Rect> {
  const _YatayKirpma();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -size.height, size.width, size.height * 2);
  @override
  bool shouldReclip(_YatayKirpma old) => false;
}
