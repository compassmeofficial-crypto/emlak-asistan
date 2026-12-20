import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Sayfaları kitap yaprağı gibi çeviren sayfa görünümü.
///
/// Parmakla yana kaydırınca öndeki sayfa sol kenarından menteşelenip çevrilir, altındaki sayfa
/// gölgeden çıkarak ortaya çıkar. Çocuklar her zaman ağaçta kalır (IndexedStack gibi), böylece
/// kaydırma konumu ve form durumu sekmeler arasında korunur.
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
  /// hareket sırasında sayfaların arkasına bu renk konur.
  final Color? zemin;

  @override
  State<KitapCevirici> createState() => _KitapCeviriciState();
}

class _KitapCeviriciState extends State<KitapCevirici> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late int _hedef;

  @override
  void initState() {
    super.initState();
    // late alan başlatıcıları ilk erişimde çalışır; didUpdateWidget'ta çok geç olurdu.
    _c = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
    _hedef = widget.index;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(KitapCevirici eski) {
    super.didUpdateWidget(eski);
    final yeni = widget.index.clamp(0, widget.children.length - 1);
    if (yeni == _hedef) return;
    _hedef = yeni;
    _git(yeni);
  }

  void _git(int hedef) {
    final fark = (hedef - _c.value).abs();
    if (fark < 0.001 || !widget.animasyon || MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = hedef.toDouble();
      return;
    }
    final ms = 340 + 80 * math.min(fark, 3.0);
    _c.animateTo(hedef.toDouble(),
        duration: Duration(milliseconds: ms.round()), curve: Curves.easeInOutCubic);
  }

  void _surukBasla(DragStartDetails d) => _c.stop();

  void _surukGuncelle(DragUpdateDetails d, double genislik) {
    final son = (widget.children.length - 1).toDouble();
    _c.value = (_c.value - d.delta.dx / genislik).clamp(0.0, son);
  }

  void _surukBitir(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final taban = _c.value;
    var h = v < -500 ? taban.ceil() : (v > 500 ? taban.floor() : taban.round());
    h = h.clamp(0, widget.children.length - 1);
    _hedef = h;
    _git(h);
    if (h != widget.index) widget.onChanged(h);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.children.length;
    return LayoutBuilder(builder: (context, kutu) {
      final w = kutu.maxWidth.isFinite && kutu.maxWidth > 0 ? kutu.maxWidth : 400.0;
      return GestureDetector(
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
                        offstage: !(i == alt || i == ust),
                        child: IgnorePointer(
                          ignoring: hareketli,
                          child: _Yaprak(
                            genislik: w,
                            rol: i == alt && hareketli
                                ? _Rol.cevrilen
                                : (i == ust ? _Rol.alttaki : _Rol.duran),
                            kesir: kesir,
                            zemin: widget.zemin,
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
      );
    });
  }
}

enum _Rol { duran, cevrilen, alttaki }

/// Her sayfanın sabit bir yapısı vardır (durumu kaybolmasın diye): dönüşüm + üç gölge katmanı.
class _Yaprak extends StatelessWidget {
  const _Yaprak({
    required this.genislik,
    required this.rol,
    required this.kesir,
    required this.child,
    this.zemin,
  });

  final double genislik;
  final _Rol rol;
  final double kesir; // 0 = alt sayfa tam yerinde, 1 = tamamen çevrildi
  final Widget child;
  final Color? zemin;

  @override
  Widget build(BuildContext context) {
    final aci = kesir * math.pi / 2;
    final sin = math.sin(aci);
    final cevrilen = rol == _Rol.cevrilen;
    final alttaki = rol == _Rol.alttaki;

    var matris = Matrix4.identity();
    var hizala = Alignment.center;
    if (cevrilen) {
      hizala = Alignment.centerLeft;
      matris
        ..setEntry(3, 2, 0.0007)
        ..rotateY(aci);
    } else if (alttaki) {
      final olcek = 0.94 + 0.06 * kesir;
      matris = Matrix4.diagonal3Values(olcek, olcek, 1);
    }

    // Çevrilen sayfa kıvrıldıkça sağa doğru kararır.
    final kivrim = cevrilen ? 0.55 * kesir : 0.0;
    // Alttaki sayfa ortaya çıktıkça aydınlanır; kıvrımın düştüğü yerde gölge vardır.
    final kararma = alttaki ? 0.35 * (1 - kesir) : 0.0;
    final golge = alttaki ? 0.45 * sin : 0.0;
    final golgeX = genislik * math.cos(aci);

    return Transform(
      alignment: hizala,
      transform: matris,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: (zemin ?? Colors.transparent).withValues(alpha: kesir > 0 ? 1 : 0),
            child: child,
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
