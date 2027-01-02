import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../gunluk.dart';
import '../../l10n.dart';
import '../aura/aura_oynatici.dart';
import '../aura/aura_tur.dart';

/// Yalnızca ileri giden kare dizisi (animasyonlu WebP); kareler sırayla çözülür.
class _Dizi {
  _Dizi(this.yol, this.adet, this.yeni);
  final String yol;
  final int adet;
  final VoidCallback yeni;
  ui.Codec? _c;
  ui.Image? kare;
  int sira = -1, _hedef = 0;
  bool _calisiyor = false, _kapandi = false, hatali = false;

  Future<void> ac() async {
    try {
      final b = await rootBundle.load(yol);
      _c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      unawaited(git(_hedef));
    } catch (e) {
      hatali = true;
      Gunluk.yaz('KURULUM sahnesi açılamadı $yol HATA $e');
    }
  }

  Future<void> git(int hedef) async {
    if (hedef > _hedef) _hedef = hedef.clamp(0, adet - 1);
    if (_calisiyor || _c == null) return;
    _calisiyor = true;
    while (!_kapandi && sira < _hedef) {
      final f = await _c!.getNextFrame();
      if (_kapandi) {
        f.image.dispose();
        break;
      }
      final eski = kare;
      kare = f.image;
      sira++;
      yeni();
      if (eski != null) WidgetsBinding.instance.addPostFrameCallback((_) => eski.dispose());
    }
    _calisiyor = false;
  }

  void kapat() {
    _kapandi = true;
    kare?.dispose();
    kare = null;
    _c?.dispose();
  }
}

/// Dosyalar yüklenirken Bodrum'da gün doğar: güneş, Compass Pro'nun amblemidir. Bitince kalemle imza atılır, Aura
/// gelip karşılar. [ilerleme] 0..1; sahne ondan geri kalabilir ama önüne geçmez.
class KurulumSahnesi extends StatefulWidget {
  const KurulumSahnesi({super.key, required this.ilerleme, required this.onBasla, this.dugme});
  final ValueNotifier<double> ilerleme;
  final VoidCallback onBasla;
  final String? dugme;

  static const olcu = Size(1008, 594);

  /// Kurulum daha hızlı bitse de gün en az bu sürede doğar.
  static const enAz = Duration(milliseconds: 8000);
  /// İmza [auraKare]'de biter ve Aura yürümeye başlar; kalan karelerde pırıltılar dökülüp söner.
  static const gunKare = 121, imzaKare = 188, auraKare = 160;

  @override
  State<KurulumSahnesi> createState() => _KurulumSahnesiState();
}

class _KurulumSahnesiState extends State<KurulumSahnesi> with TickerProviderStateMixin {
  late final _gun = _Dizi('assets/kurulum/gun.webp', KurulumSahnesi.gunKare, _yenile);
  late final _imza = _Dizi('assets/kurulum/imza.webp', KurulumSahnesi.imzaKare, _yenile);
  late final _aura = AuraOynatici(this);
  late final Ticker _t;
  Duration _once = Duration.zero;
  double _q = 0, _imzaSn = -1;
  bool _auraGeldi = false, _balon = false;

  // Fareye tepkiler (turdakiyle aynı)
  static const _olcek = .62;
  Size _boy = KurulumSahnesi.olcu;
  Offset _fare = const Offset(-999, -999);
  bool _yeniGeldi = true;
  int _kovala = 0;
  Timer? _oyalan, _tepkiBit;
  DateTime? _tepki;
  List<AuraSoz> _sozler = const [];

  double get _taban => _boy.height - 10;
  double get _basX => _aura.x * _olcek;

  /// Başının çevresi ya da gövdesi; karşılama balonu dışarıda kalır.
  bool get _yakin =>
      _balon &&
      _fare.dy > _taban - 575 * _olcek &&
      ((_fare - Offset(_basX, _taban - 488 * _olcek)).distance <= 105 * _olcek ||
          (_fare.dx - _basX).abs() <= 100 * _olcek);

  void _hareket(Offset p) {
    _fare = p;
    if (!_yakin) {
      _yeniGeldi = true;
      _oyalan?.cancel();
      _oyalan = null;
      return;
    }
    _oyalan ??= Timer.periodic(const Duration(milliseconds: 350), (z) {
      if (mounted && _yakin) return _kovalama();
      z.cancel();
      _oyalan = null;
    });
  }

  void _kovalama() {
    if (_kovala >= 3 || !_yeniGeldi || _tepki != null || (_aura.klip != 'dinlen' && _aura.klip != 'tut')) return;
    _yeniGeldi = false;
    _kovala++;
    // Fare solundaysa oraya döner, bitince yine balona bakar.
    final don = _fare.dx < _basX != _aura.ters;
    final g = don ? AuraOynatici.donusSn : 0.0;
    final (klip, sn, sozler) = switch (_kovala) {
      1 => ('sinek1', 7.3, [AuraSoz(g + 1.0, 1.9, L.t('aura.kis')), AuraSoz(g + 3.4, 2.6, L.t('aura.sinek_sandim'))]),
      2 => ('sinek2', 6.2, [AuraSoz(g + 1.15, 2.8, L.t('aura.uzak_tut')), AuraSoz(g + 4.1, 1.7, L.t('aura.neyse'))]),
      _ => ('sinek3', 5.4, const <AuraSoz>[]),
    };
    _aura.oynat([if (don) 'cevir', klip, if (don) 'cevir']);
    setState(() {
      _sozler = sozler;
      _tepki = DateTime.now();
    });
    _tepkiBit?.cancel();
    _tepkiBit = Timer(Duration(milliseconds: ((sn + g) * 1000).round()), () {
      if (mounted) setState(() => _tepki = null);
    });
  }

  void _yenile() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _gun.ac();
    _t = createTicker(_adim)..start();
  }

  void _adim(Duration t) {
    final dt = ((t - _once).inMicroseconds / 1e6).clamp(0.0, .1);
    _once = t;
    if (_imzaSn < 0) {
      final once = _q;
      _q = (_q + dt * 1000 / KurulumSahnesi.enAz.inMilliseconds).clamp(0.0, widget.ilerleme.value);
      if (_q != once) {
        unawaited(_gun.git((_q * (KurulumSahnesi.gunKare - 1)).floor()));
        setState(() {});
      }
      if (_q > .7 && _imza._c == null && !_imza._calisiyor && !_imza.hatali) {
        _imza._calisiyor = true;
        unawaited(_imza.ac().whenComplete(() => _imza._calisiyor = false));
      }
      if (_q >= 1 && (_gun.sira >= KurulumSahnesi.gunKare - 1 || _gun.hatali)) _imzaSn = 0;
    } else {
      _imzaSn += dt;
      final k = (_imzaSn * 25).floor();
      unawaited(_imza.git(k));
      if (_imzaSn < 2) setState(() {}); // yazının sönüşü
      if (!_auraGeldi && k >= KurulumSahnesi.auraKare) unawaited(_auraGelsin());
    }
  }

  Future<void> _auraGelsin() async {
    _auraGeldi = true;
    try {
      _aura.x = -90;
      await _aura.hazirla();
      if (!mounted) return;
      setState(() {});
      _aura.oynat([..._aura.yuruyus(160), 'selam', 'goster', 'tut', 'indir']);
    } catch (e) {
      Gunluk.yaz('KURULUM Aura HATA $e');
    }
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    if (mounted) setState(() => _balon = true);
  }

  @override
  void dispose() {
    _oyalan?.cancel();
    _tepkiBit?.cancel();
    _t.dispose();
    _gun.kapat();
    _imza.kapat();
    _aura.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kare = _imzaSn >= 0 && _imza.kare != null ? _imza.kare : _gun.kare;
    final yazi = _imzaSn < 0 ? 1.0 : (1 - (_imzaSn - .6) / .6).clamp(0.0, 1.0);
    const golge = [Shadow(blurRadius: 6, color: Color(0xCC000A19), offset: Offset(1, 2))];
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF0A1226)),
          if (kare != null) RawImage(image: kare, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
          if (yazi > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Opacity(
                opacity: yazi,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(34, 60, 34, 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00040E1E), Color(0xC3040E1E)],
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            L.t(_q < 1 ? 'kur.yukleniyor' : 'kur.yuklendi'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              shadows: golge,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        '%${(_q * 100).floor()}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Color(0xFFFFDA78),
                          fontSize: 46,
                          fontWeight: FontWeight.w800,
                          shadows: golge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_auraGeldi)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (_, k) {
                  _boy = k.biggest;
                  return MouseRegion(
                    onHover: (e) => _hareket(e.localPosition),
                    onExit: (_) => _hareket(const Offset(-999, -999)),
                    child: CustomPaint(painter: AuraRessam(_aura, _olcek, _taban), isComplex: true),
                  );
                },
              ),
            ),
          if (_tepki case final an?)
            for (final z in _sozler)
              AuraSozBalonu(
                key: ValueKey((an, z.bas)),
                soz: z,
                bas: an,
                x: _basX,
                alt: _boy.height - (_taban - 560 * _olcek),
                genislik: _boy.width,
              ),
          if (_balon)
            Positioned(
              left: 205,
              right: 22,
              bottom: 22,
              child: _KarsilamaBalonu(dugme: widget.dugme ?? L.t('kur.basla'), onBasla: widget.onBasla),
            ),
        ],
      ),
    );
  }
}

class _KarsilamaBalonu extends StatelessWidget {
  const _KarsilamaBalonu({required this.dugme, required this.onBasla});
  final String dugme;
  final VoidCallback onBasla;

  @override
  Widget build(BuildContext context) {
    final b = L.t('kur.aura_baslik'), s = L.t('kur.aura_soz');
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + (b.length + s.length) * 26),
      builder: (_, v, _) {
        final n = (v * (b.length + s.length)).floor();
        Text yaz(String m, int gorunen, TextStyle st) => Text.rich(
          TextSpan(
            children: [
              TextSpan(text: m.substring(0, gorunen), style: st),
              TextSpan(text: m.substring(gorunen), style: st.copyWith(color: Colors.transparent)),
            ],
          ),
        );
        return Opacity(
          opacity: (v * 8).clamp(0, 1),
          child: CustomPaint(
            painter: const _Kuyruklu(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        yaz(
                          b,
                          n.clamp(0, b.length),
                          const TextStyle(color: Color(0xFFA8700C), fontSize: 20, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        yaz(
                          s,
                          (n - b.length).clamp(0, s.length),
                          const TextStyle(color: Color(0xFF0B1F3A), fontSize: 16, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  AnimatedOpacity(
                    opacity: v > .98 ? 1 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: FilledButton(
                      autofocus: true,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFF0C768),
                        foregroundColor: const Color(0xFF0B1F3A),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
                        textStyle: Theme.of(
                          context,
                        ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: onBasla,
                      child: Text(dugme),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Kuyruklu extends CustomPainter {
  const _Kuyruklu();
  @override
  void paint(Canvas c, Size b) {
    Path yol(double i) => Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & b).deflate(i), Radius.circular(18 - i))),
      Path()
        ..moveTo(18 + i, 6 + i)
        ..lineTo(-26 + i * 2, -28 + i * 2)
        ..lineTo(56 - i, 4 + i)
        ..close(),
    );
    c.drawShadow(yol(0), Colors.black, 10, false);
    c.drawPath(yol(0), Paint()..color = const Color(0xFFE9B94E));
    c.drawPath(yol(2.5), Paint()..color = const Color(0xFFFFFCF3));
  }

  @override
  bool shouldRepaint(_Kuyruklu o) => false;
}
