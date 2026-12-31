import '../l10n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../gunluk.dart';

/// Uygulama adı; tek yerden değişsin diye burada.
const String kUygulamaAdi = 'Compass Pro';
String get kSlogan => L.t('acilis_ekrani.dogru_fiyat_dogru_karar');

/// Açılış ekranının altındaki imza.
const String kImza = 'by Raina Kara';

/// Programın tam adı: Windows simgesi, pencere başlığı, Başlat menüsü ve kurulum dosyası. Bu ad KİLİTLİDİR (Omega
/// onayı 31.12.2026): tool/ad_kilidi.py ve test/ad_kilidi_test.dart başka ad yazılınca derlemeyi durdurur.
const String kTamAd = '$kUygulamaAdi $kImza';

/// Açılış animasyonunun toplam süresi (tek yerden).
const Duration kAcilisSuresi = Duration(milliseconds: 5800);

/// Logo animasyonu 3,4 sn'lik zaman çizelgesine göre yazıldı; toplam süre imza için uzatıldı.
final double _logoOlcek = kAcilisSuresi.inMilliseconds / 3400;

/// Açılışta ~5,8 sn'lik animasyon gösterir, sonra [child]'a yumuşakça geçer.
/// Ekrana dokunmak animasyonu atlar.
class AcilisKapisi extends StatefulWidget {
  const AcilisKapisi({super.key, required this.child, this.sure = kAcilisSuresi, this.onBitti});
  final Widget child;
  final Duration sure;

  /// Animasyon bitince (ya da dokunup atlanınca) bir kez çağrılır.
  final VoidCallback? onBitti;

  @override
  State<AcilisKapisi> createState() => _AcilisKapisiState();
}

class _AcilisKapisiState extends State<AcilisKapisi> with SingleTickerProviderStateMixin {
  // preserve: sistemde "animasyonları kaldır" (ya da animasyon ölçeği 0) olsa bile
  // açılış animasyonu normal hızda oynar; marka ekranı kısa ve atlanabilir olduğu için.
  late final AnimationController _c = AnimationController(
      vsync: this, duration: widget.sure, animationBehavior: AnimationBehavior.preserve);
  bool _bitti = false;
  bool _basladi = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _bitir();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_basladi) return;
    _basladi = true;
    Gunluk.acilis('animasyon başladı (süresi ${widget.sure.inMilliseconds} ms)');
    _c.forward();
  }

  void _bitir() {
    if (!mounted || _bitti) return;
    Gunluk.acilis(_c.isCompleted ? 'animasyon bitti' : 'animasyon dokunarak geçildi');
    setState(() => _bitti = true);
    widget.onBitti?.call();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: _bitti
          ? KeyedSubtree(key: const ValueKey('uygulama'), child: widget.child)
          : GestureDetector(
              key: const ValueKey('acilis'),
              behavior: HitTestBehavior.opaque,
              onTap: _bitir,
              child: AcilisEkrani(animasyon: _c),
            ),
    );
  }
}

/// Açılış ekranı: logo 5 (lacivert zemin, altın pusula + şehir + ev). Emblem ve yazı iki şeffaf
/// katmandır (tool/logo/logo5_hazirla.py üretir); animasyon bu katmanlar üzerinde oynar:
/// altın ışıma açılır, emblem büyüyerek belirir, üzerinden ışık geçer, yazı ortadan açılır.
/// [animasyon] 1'e vardığında tamamlanmış logo görünür.
class AcilisEkrani extends StatelessWidget {
  const AcilisEkrani({super.key, required this.animasyon});
  final Animation<double> animasyon;

  /// Katman görsellerinin en/boy oranı (1044 x 991).
  static const double _oran = 1044 / 991;

  static double _a(double t, double a, double b, [Curve e = Curves.easeOutCubic]) =>
      e.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  /// Çapraz bir ışık bandı [p] (0..1) konumunda çocuğun üstünden geçer; yalnızca çocuğun
  /// opak piksellerine boyar.
  static Widget _parilti(Widget cocuk, double p, {double siddet = 0.55}) {
    if (p <= 0 || p >= 1) return cocuk;
    final c = p * 1.4 - 0.2; // bandın merkezi -0.2..1.2 arasında kayar
    double k(double v) => v.clamp(0.0, 1.0);
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0x00FFFFFF),
          Color.fromRGBO(255, 255, 255, siddet),
          const Color(0x00FFFFFF),
        ],
        stops: [k(c - 0.12), k(c), k(c + 0.12)],
      ).createShader(r),
      child: cocuk,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ekran = MediaQuery.sizeOf(context).width;
    final genislik = math.min(ekran * 0.94, 470.0);
    return Scaffold(
      backgroundColor: const Color(0xFF07244F),
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/logo/zemin.png',
            fit: BoxFit.cover, filterQuality: FilterQuality.high, gaplessPlayback: true),
        SafeArea(
          child: Stack(fit: StackFit.expand, children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 56,
              child: AnimatedBuilder(
                animation: animasyon,
                builder: (context, _) => _Imza(t: animasyon.value),
              ),
            ),
            Center(
              child: AnimatedBuilder(
              animation: animasyon,
              builder: (context, _) {
                final t = (animasyon.value * _logoOlcek).clamp(0.0, 1.0);
                final isik = _a(t, 0.0, 0.55, Curves.easeOut);
                final nabiz = 0.5 + 0.5 * math.sin(t * math.pi * 2 * 1.5);
                final ambGiris = _a(t, 0.02, 0.30);
                final ambOlcek = 0.80 + 0.20 * _a(t, 0.02, 0.48, Curves.easeOutBack);
                final yaziAcil = _a(t, 0.52, 0.82);
                final yaziGiris = _a(t, 0.52, 0.70);
                return Semantics(
                  label: kUygulamaAdi,
                  child: SizedBox(
                    key: const ValueKey('acilis-logo'),
                    width: genislik,
                    height: genislik / _oran,
                    child: Stack(fit: StackFit.expand, children: [
                      // Arkadan yükselen altın ışıma (emblemin arkasında).
                      Align(
                        alignment: const Alignment(0, -0.22),
                        child: Opacity(
                          opacity: (isik * (0.55 + 0.25 * nabiz)).clamp(0.0, 1.0),
                          child: Container(
                            width: genislik * (0.55 + 0.35 * isik),
                            height: genislik * (0.55 + 0.35 * isik),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [Color(0x66E9B94E), Color(0x1AE9B94E), Color(0x00E9B94E)],
                                stops: [0, 0.55, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: ambGiris,
                        child: Transform.scale(
                          scale: ambOlcek,
                          alignment: const Alignment(0, -0.2),
                          child: _parilti(
                              Image.asset('assets/logo/amblem.png',
                                  fit: BoxFit.fill, filterQuality: FilterQuality.high, gaplessPlayback: true),
                              _a(t, 0.44, 0.72, Curves.easeInOut)),
                        ),
                      ),
                      if (yaziGiris > 0)
                        Center(
                          child: Opacity(
                          opacity: yaziGiris,
                          child: ClipRect(
                            child: Align(
                              widthFactor: math.max(0.001, yaziAcil),
                              child: SizedBox(
                                width: genislik,
                                height: genislik / _oran,
                                child: _parilti(
                                    Image.asset('assets/logo/yazi.png',
                                        fit: BoxFit.fill,
                                        filterQuality: FilterQuality.high,
                                        gaplessPlayback: true),
                                    _a(t, 0.78, 0.97, Curves.easeInOut),
                                    siddet: 0.45),
                              ),
                            ),
                          ),
                        ),
                        ),
                    ]),
                  ),
                );
              },
            ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// "by Raina Kara": altın renkli el yazısı; soldan sağa yazılır, ucunda parlak bir kalem ışığı
/// gezer, yazıldıktan sonra nabız gibi parlar ve üzerinden bir ışık geçer.
class _Imza extends StatelessWidget {
  const _Imza({required this.t});
  final double t; // 0..1, açılışın tamamı

  static const double _yazBas = 0.56, _yazSon = 0.80;
  static const TextStyle _stil = TextStyle(
    fontFamily: 'GreatVibes',
    fontSize: 38,
    height: 1.1,
  );

  @override
  Widget build(BuildContext context) {
    final yazi = Curves.easeInOut.transform(((t - _yazBas) / (_yazSon - _yazBas)).clamp(0.0, 1.0));
    if (yazi <= 0) return const SizedBox(height: 52);
    final bitti = yazi >= 1;
    final nabiz = bitti ? 0.5 + 0.5 * math.sin((t - _yazSon) * math.pi * 2 * 5) : 0.0;
    final tp = TextPainter(
      text: const TextSpan(text: kImza, style: _stil),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 28, h = tp.height + 12;
    final parilti = ((t - _yazSon) / (1 - _yazSon)).clamp(0.0, 1.0);
    final c = parilti * 1.4 - 0.2;
    double k(double v) => v.clamp(0.0, 1.0);
    final rect = Rect.fromLTWH(0, 0, tp.width, tp.height);

    // ShaderMask kullanılmaz: iç içe maskeler bazı telefonlarda yazıyı siliyor ya da leke bırakıyordu.
    // Altın renk ve parıltı, yazının kendi boyasına (foreground shader) verilir.
    final glow = (0.35 + 0.65 * yazi) * (bitti ? 0.75 + 0.25 * nabiz : 1.0);
    final altin = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFB98A2C), Color(0xFFF6D88A)],
        stops: [0, 0.4, 0.75, 1],
      ).createShader(rect);
    Widget metin = Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
      Text(
        kImza,
        key: const ValueKey('acilis-imza'),
        style: _stil.copyWith(foreground: altin, shadows: [
          Shadow(color: const Color(0xFFE9B94E).withValues(alpha: 0.85 * glow), blurRadius: 8 + 10 * nabiz),
          Shadow(color: const Color(0xFFFFD98A).withValues(alpha: 0.5 * glow), blurRadius: 22),
        ]),
      ),
      if (parilti > 0 && parilti < 1)
        Text(
          kImza,
          style: _stil.copyWith(
            foreground: Paint()
              ..shader = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: const [Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF)],
                stops: [k(c - 0.1), k(c), k(c + 0.1)],
              ).createShader(rect),
          ),
        ),
    ]);
    // Yazılma: soldan sağa açılan kesim. Dikeyde ve bitince yatayda pay bırakılır ki parlama kesilmesin.
    if (!bitti) {
      metin = ClipRect(clipper: _SolKesim(yazi), child: metin);
    }
    return Semantics(
      label: kImza,
      child: Center(
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            metin,
            if (!bitti)
              Positioned(
                left: 14 + (w - 28) * yazi - 9,
                top: h / 2 - 9,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0xFFFFF3C4), Color(0x99E9B94E), Color(0x00E9B94E)],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Soldan [oran] kadarını gösterir; üst, alt ve sol taraf parlama için geniş tutulur.
class _SolKesim extends CustomClipper<Rect> {
  const _SolKesim(this.oran);
  final double oran;

  @override
  Rect getClip(Size size) {
    const pay = 40.0;
    return Rect.fromLTRB(-pay, -pay, size.width * oran + (oran >= 1 ? pay : 0), size.height + pay);
  }

  @override
  bool shouldReclip(_SolKesim old) => old.oran != oran;
}
