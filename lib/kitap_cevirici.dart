import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Sayfaları kitap yaprağı gibi kıvırarak çeviren sayfa görünümü.
///
/// Çevrilen sayfanın görüntüsü alınır ve silindir biçiminde bükülerek sağ kenardan sola doğru
/// soyulur; arka yüzü görünür, altındaki sayfa gölgeden çıkar. Görüntü henüz hazır değilse
/// (ilk dokunuşta) sayfa sert bir yaprak gibi döner. Çocuklar her zaman ağaçta kalır
/// (IndexedStack gibi), böylece kaydırma konumu ve form durumu sekmeler arasında korunur.
class KitapCevirici extends StatefulWidget {
  const KitapCevirici({
    super.key,
    required this.children,
    required this.index,
    required this.onChanged,
    this.kaydirma = true,
    this.animasyon = true,
    this.zemin,
  });

  final List<Widget> children;
  final int index;
  final ValueChanged<int> onChanged;

  /// Parmakla kaydırma açık mı (turda kapatılır).
  final bool kaydirma;

  /// Dışarıdan index değişince çevirme animasyonu oynasın mı.
  final bool animasyon;

  /// Sayfalar saydamsa (arkada filigran varsa) çevrilirken alttakini göstermesin diye
  /// hareket sırasında sayfaların arkasına bu renk konur. Kıvrılan sayfanın arka yüzü de bu renktir.
  final Color? zemin;

  @override
  State<KitapCevirici> createState() => _KitapCeviriciState();
}

class _KitapCeviriciState extends State<KitapCevirici> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late int _hedef;
  late List<GlobalKey> _anahtarlar;
  final _gorseller = <int, ui.Image>{};
  final _hayalet = <int>{};
  bool _surukleme = false;

  @override
  void initState() {
    super.initState();
    // late alan başlatıcıları ilk erişimde çalışır; didUpdateWidget'ta çok geç olurdu.
    _c = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
    _hedef = widget.index;
    _anahtarlar = List.generate(widget.children.length, (_) => GlobalKey());
    _c.addStatusListener((durum) {
      if (durum == AnimationStatus.completed && !_surukleme) _gorselleriBosalt();
    });
  }

  @override
  void dispose() {
    _gorselleriBosalt();
    _c.dispose();
    super.dispose();
  }

  void _gorselleriBosalt() {
    for (final g in _gorseller.values) {
      g.dispose();
    }
    _gorseller.clear();
  }

  @override
  void didUpdateWidget(KitapCevirici eski) {
    super.didUpdateWidget(eski);
    if (_anahtarlar.length != widget.children.length) {
      _anahtarlar = List.generate(widget.children.length, (_) => GlobalKey());
      _gorselleriBosalt();
    }
    final yeni = widget.index.clamp(0, widget.children.length - 1);
    if (yeni == _hedef) return;
    _hedef = yeni;
    _git(yeni);
  }

  /// Sayfanın görüntüsünü alır. Sayfa şu an çizilmiyorsa (görünmeyen komşu) bir iki kare boyunca
  /// neredeyse saydam çizdirilir; kullanıcı bunu görmez.
  Future<void> _gorselAl(int i) async {
    if (!mounted || i < 0 || i >= widget.children.length || _gorseller.containsKey(i)) return;
    try {
      final gorunur = i == _c.value.round() && !_c.isAnimating;
      if (!gorunur) {
        setState(() => _hayalet.add(i));
        await WidgetsBinding.instance.endOfFrame;
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted) return;
      final ro = _anahtarlar[i].currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary) {
        final dpr = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
        final img = await ro.toImage(pixelRatio: dpr);
        if (!mounted) {
          img.dispose();
          return;
        }
        _gorseller.remove(i)?.dispose();
        _gorseller[i] = img;
      }
    } catch (_) {
      // Görüntü alınamazsa (ör. web arka ucu) sert yaprak animasyonu kullanılır.
    } finally {
      if (mounted && _hayalet.remove(i)) setState(() {});
    }
  }

  Future<void> _git(int hedef) async {
    final fark = (hedef - _c.value).abs();
    if (fark < 0.001 || !widget.animasyon || MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = hedef.toDouble();
      return;
    }
    // İlk çevrilecek sayfa (ikisinden küçük olan) kıvrılacağı için görüntüsü önceden alınır.
    final ilk = math.min(_c.value.round(), hedef);
    if (!_c.isAnimating && _c.value == _c.value.roundToDouble()) {
      await _gorselAl(ilk);
      if (!mounted || _hedef != hedef) return;
    }
    final ms = (460 + 90 * math.min(fark, 3.0)) * 1.5625;
    _c.animateTo(hedef.toDouble(),
        duration: Duration(milliseconds: ms.round()), curve: Curves.easeInOutCubic);
  }

  void _dokunmaBasla(PointerDownEvent e) {
    if (!widget.kaydirma || _c.isAnimating || _c.value != _c.value.roundToDouble()) return;
    // Sayfa içeriği değişmiş olabilir; eski görüntüler atılıp yenileri alınır.
    _gorselleriBosalt();
    final k = _c.value.round();
    _gorselAl(k);
    _gorselAl(k - 1);
  }

  void _surukBasla(DragStartDetails d) {
    _surukleme = true;
    _c.stop();
  }

  void _surukGuncelle(DragUpdateDetails d, double genislik) {
    final son = (widget.children.length - 1).toDouble();
    _c.value = (_c.value - d.delta.dx / genislik).clamp(0.0, son);
  }

  void _surukBitir(DragEndDetails d) {
    _surukleme = false;
    final v = d.primaryVelocity ?? 0;
    final taban = _c.value;
    var h = v < -500 ? taban.ceil() : (v > 500 ? taban.floor() : taban.round());
    h = h.clamp(0, widget.children.length - 1);
    _hedef = h;
    final fark = (h - _c.value).abs();
    if (fark < 0.001) {
      _c.value = h.toDouble();
      _gorselleriBosalt();
    } else {
      _c.animateTo(h.toDouble(),
          duration: Duration(milliseconds: ((300 + 260 * fark) * 1.5625).round()), curve: Curves.easeOutCubic);
    }
    if (h != widget.index) widget.onChanged(h);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.children.length;
    return LayoutBuilder(builder: (context, kutu) {
      final w = kutu.maxWidth.isFinite && kutu.maxWidth > 0 ? kutu.maxWidth : 400.0;
      return Listener(
        onPointerDown: _dokunmaBasla,
        child: GestureDetector(
          onHorizontalDragStart: widget.kaydirma ? _surukBasla : null,
          onHorizontalDragUpdate: widget.kaydirma ? (d) => _surukGuncelle(d, w) : null,
          onHorizontalDragEnd: widget.kaydirma ? _surukBitir : null,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final t = _c.value.clamp(0.0, n - 1.0);
                final alt = t.floor().clamp(0, n - 1);
                var kesir = t - alt;
                if (alt >= n - 1 || kesir < 0.0005) kesir = 0;
                final hareketli = kesir > 0;
                final ust = hareketli ? alt + 1 : -1;
                // Alt sayfa (çevrilen) üstte boyansın diye çocuklar büyükten küçüğe dizilir.
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    for (var i = n - 1; i >= 0; i--)
                      Positioned.fill(
                        child: Offstage(
                          offstage: !(i == alt || i == ust || _hayalet.contains(i)),
                          child: IgnorePointer(
                            ignoring: hareketli || _hayalet.contains(i),
                            child: _Yaprak(
                              genislik: w,
                              rol: i == alt && hareketli
                                  ? _Rol.cevrilen
                                  : (i == ust ? _Rol.alttaki : _Rol.duran),
                              kesir: kesir,
                              zemin: widget.zemin,
                              anahtar: _anahtarlar[i],
                              gorsel: (i == alt && hareketli) ? _gorseller[i] : null,
                              hayalet: _hayalet.contains(i) && !(i == alt || i == ust),
                              kivrimVar: _gorseller[alt] != null && hareketli,
                              child: widget.children[i],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    });
  }
}

enum _Rol { duran, cevrilen, alttaki }

/// Her sayfanın sabit bir yapısı vardır (durumu kaybolmasın diye): saydamlık + görüntü sınırı +
/// dönüşüm + gölge katmanları.
class _Yaprak extends StatelessWidget {
  const _Yaprak({
    required this.genislik,
    required this.rol,
    required this.kesir,
    required this.child,
    required this.anahtar,
    this.zemin,
    this.gorsel,
    this.hayalet = false,
    this.kivrimVar = false,
  });

  final double genislik;
  final _Rol rol;
  final double kesir; // 0 = alt sayfa tam yerinde, 1 = tamamen çevrildi
  final Widget child;
  final GlobalKey anahtar;
  final Color? zemin;
  final ui.Image? gorsel;
  final bool hayalet;
  final bool kivrimVar; // çevrilen sayfa kıvrımla çiziliyor; sert yaprak gölgesi kapatılır

  @override
  Widget build(BuildContext context) {
    final aci = kesir * math.pi / 2;
    final sin = math.sin(aci);
    final cevrilen = rol == _Rol.cevrilen;
    final alttaki = rol == _Rol.alttaki;
    final kivrilir = cevrilen && gorsel != null;

    // Görüntü hazırsa sayfa kıvrılarak çizilir; yoksa sert yaprak gibi döner.
    var matris = Matrix4.identity();
    var hizala = Alignment.center;
    if (cevrilen && !kivrilir) {
      hizala = Alignment.centerLeft;
      matris
        ..setEntry(3, 2, 0.0007)
        ..rotateY(aci);
    } else if (alttaki) {
      final olcek = 0.94 + 0.06 * kesir;
      matris = Matrix4.diagonal3Values(olcek, olcek, 1);
    }

    final kivrim = cevrilen && !kivrilir ? 0.55 * kesir : 0.0;
    final kararma = alttaki && zemin != null ? 0.35 * (1 - kesir) : 0.0;
    final golge = alttaki && !kivrimVar ? 0.45 * sin : 0.0;
    final golgeX = genislik * math.cos(aci);

    return Transform(
      alignment: hizala,
      transform: matris,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Kıvrılırken gerçek sayfa gizlenir (görüntüsü çizilir); hayalet modda görüntü almak için
          // neredeyse saydam çizilir.
          Opacity(
            opacity: hayalet ? 1 / 255 : (kivrilir ? 0 : 1),
            child: RepaintBoundary(
              key: anahtar,
              child: ColoredBox(
                color: (zemin ?? Colors.transparent).withValues(alpha: kesir > 0 || hayalet ? 1 : 0),
                child: child,
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _KivrimRessami(gorsel: kivrilir ? gorsel : null, kesir: kesir, zemin: zemin),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: kivrim)],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: kararma))),
          ),
          Positioned(
            left: golgeX,
            width: 90,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black.withValues(alpha: golge), Colors.black.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sayfa görüntüsünü silindir biçiminde büker. Kıvrım çizgisi sağ kenardan sola ilerler;
/// kıvrımın önü sayfanın yüzü, arkası (yarım turdan sonrası) kâğıdın arka yüzüdür.
class _KivrimRessami extends CustomPainter {
  _KivrimRessami({required this.gorsel, required this.kesir, required this.zemin});

  final ui.Image? gorsel;
  final double kesir;
  final Color? zemin;

  static const _sutun = 64;

  @override
  void paint(Canvas canvas, Size size) {
    final g = gorsel;
    if (g == null || kesir <= 0) return;
    final w = size.width, h = size.height;
    final r = w * 0.12;
    // Kıvrım çizgisinin konumu: sağ kenardan başlar, bükülen kısım tamamen sola çıkana kadar gider.
    final f = w - kesir * (w + math.pi * r);
    final kx = g.width / w;
    final kh = g.height.toDouble();

    // Her u için ekran x'i, yükseklik z'si ve silindir açısı.
    (double, double, double) nokta(double u) {
      final s = u - f;
      if (s <= 0) return (u, 0, 0);
      final th = s / r;
      if (th < math.pi) return (f + r * math.sin(th), r * (1 - math.cos(th)), th);
      return (f - (s - math.pi * r), 2 * r, math.pi);
    }

    final koyu = zemin != null && zemin!.computeLuminance() < 0.3;
    final arka = zemin == null ? null : Color.lerp(zemin, Colors.white, koyu ? 0.16 : 0.45);
    for (var i = 0; i < _sutun; i++) {
      final u0 = w * i / _sutun, u1 = w * (i + 1) / _sutun;
      final a = nokta(u0), b = nokta(u1);
      final xa = a.$1, xb = b.$1;
      final sol = math.min(xa, xb), sag = math.max(xa, xb);
      if (sag < -2 || sol > w + 2) continue;
      final z = (a.$2 + b.$2) / 2;
      final th = (a.$3 + b.$3) / 2;
      final olcek = 1 + z * 0.0010;
      final dst = Rect.fromLTRB(sol - 0.35, h / 2 - h * olcek / 2, sag + 0.35, h / 2 + h * olcek / 2);
      final src = Rect.fromLTRB(u0 * kx, 0, u1 * kx, kh);
      final onYuz = th < math.pi / 2;
      if (onYuz) {
        final l = (1 - 0.42 * math.sin(th)).clamp(0.0, 1.0);
        if (zemin != null) {
          // Görüntü saydam alanlar içerir (filigran görünsün diye); altındaki sayfa sızmasın.
          canvas.drawRect(
              dst,
              Paint()
                ..isAntiAlias = false
                ..color = Color.lerp(Colors.black, zemin, l)!);
        }
        final p = Paint()
          ..isAntiAlias = false
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(Color.fromRGBO((l * 255).round(), (l * 255).round(), (l * 255).round(), 1), BlendMode.modulate);
        canvas.drawImageRect(g, src, dst, p);
      } else {
        final l = (0.58 - 0.30 * math.cos(th)).clamp(0.0, 1.0); // θ=π/2 → 0.58, θ=π → 0.88
        if (arka != null) {
          canvas.drawRect(
              dst,
              Paint()
                ..isAntiAlias = false
                ..color = Color.lerp(Colors.black, arka, l)!);
          // Kâğıdın arkasından hafifçe görünen ön yüz.
          canvas.drawImageRect(
              g,
              src,
              dst,
              Paint()
                ..isAntiAlias = false
                ..filterQuality = FilterQuality.low
                ..color = Colors.white.withValues(alpha: 0.12));
        } else {
          final k = (l * 255).round();
          canvas.drawImageRect(
              g,
              src,
              dst,
              Paint()
                ..isAntiAlias = false
                ..filterQuality = FilterQuality.low
                ..colorFilter = ColorFilter.mode(Color.fromRGBO(k, k, k, 1), BlendMode.modulate));
        }
      }
    }

    // Kıvrımın altındaki sayfaya düşen gölge.
    final gx = f + r;
    if (gx < w) {
      final rect = Rect.fromLTWH(gx, 0, 70, h);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.centerLeft, rect.centerRight,
              [Colors.black.withValues(alpha: 0.38), Colors.black.withValues(alpha: 0)]),
      );
    }
  }

  @override
  bool shouldRepaint(_KivrimRessami eski) =>
      eski.kesir != kesir || eski.gorsel != gorsel || eski.zemin != zemin;
}
