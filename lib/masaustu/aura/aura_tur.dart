import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../l10n.dart';
import '../ag/ag_motor.dart';
import '../ortak.dart';
import 'aura_oynatici.dart';
import 'ornek_ofis.dart';
import 'tur_hedef.dart';

/// Turdaki bir durak: gösterilen yerler ve anlatım.
class _Durak {
  const _Durak(this.ad, [this.hedef = const []]);
  final String ad;
  final List<String> hedef;
}

/// Aura'nın küçük balonda söylediği söz: tepkinin kaçıncı saniyesinde, ne kadar süreyle.
class AuraSoz {
  const AuraSoz(this.bas, this.sure, this.baslik, [this.metin = '']);
  final double bas, sure;
  final String baslik, metin;
}

/// Rehberli tur: Aura ekranda yürüyerek programın bölümlerini anlatır. Program bu sırada arkada açıktır ama
/// tıklanmaz; gerçek kayıt yoksa örnek kayıtlar görünür ([ornekOfis]).
class AuraTuru extends StatefulWidget {
  const AuraTuru({super.key, required this.s, required this.onBitti});
  final AppState s;
  final VoidCallback onBitti;

  @override
  State<AuraTuru> createState() => _AuraTuruState();
}

class _AuraTuruState extends State<AuraTuru> with TickerProviderStateMixin {
  late final _o = AuraOynatici(this);
  late final _perde = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  final _kok = GlobalKey();
  late final List<_Durak> _duraklar = [
    const _Durak('selam'),
    const _Durak('musteri', ['musteriler']),
    const _Durak('portfoy', ['portfoy', 'one_cikan']),
    const _Durak('harita', ['harita']),
    const _Durak('ajanda', ['ajanda']),
    const _Durak('piyasa', ['kurlar', 'akis']),
    if (AgMotor.ornek.yetkili('yedek')) const _Durak('yedek', ['profil']),
    const _Durak('son'),
  ];

  int _i = 0;

  /// Her yola çıkışta artar; yarım kalan eski yolun işleri çalışmaz.
  int _yolNo = 0;
  bool _olculuyor = false;
  List<Rect> _delik = const [], _eskiDelik = const [];
  double _hedefX = 0;
  Size _boy = Size.zero;

  /// Anlatım balonunun yazılmaya başladığı an; null: balon yok.
  DateTime? _yazi;
  bool _bitiyor = false, _basladi = false;

  // Şakalar
  int _kovala = 0, _tik = 0;
  DateTime _sonTepki = DateTime(0);
  List<AuraSoz> _sozler = const [];
  DateTime? _tepki;
  Timer? _tepkiBit;
  Timer? _oyalan;
  Offset _fare = Offset.zero;

  /// Son şakadan sonra fare uzaklaşıp yeniden mi geldi; yanında duran ya da oradan giden fareye şaka yapılmaz.
  bool _yeniGeldi = true;
  bool _dugme = false;

  double get _s => _boy.height <= 0 ? .6 : min(_boy.height * .47, 460) / 541;
  double get _taban => _boy.height - 6;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _basla());
  }

  Future<void> _basla() async {
    if (widget.s.mulkler.isEmpty && widget.s.musteriler.isEmpty) {
      TurDurumu.ornek.value = await ornekOfis(widget.s);
    }
    await _o.hazirla();
    // Müşteriler satırı kısa pencerede menünün kaydırılan kısmında kalmış olabilir.
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _o
      ..ters = false
      ..x = -140 / _s;
    setState(() => _basladi = true);
    unawaited(_git(0));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tus);
    _tepkiBit?.cancel();
    _oyalan?.cancel();
    _o.dispose();
    _perde.dispose();
    super.dispose();
  }

  bool _tus(KeyEvent e) {
    if (e is! KeyDownEvent || _bitiyor) return false;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      _bitir();
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.enter) {
      _ileri();
      return true;
    }
    return false;
  }

  // ---------------- Duraklar ----------------

  Future<void> _git(int i) async {
    // Durağa göre yayın akışı açılıp kapanır; yerler ondan sonra ölçülür.
    final no = ++_yolNo;
    setState(() {
      _i = i;
      _yazi = null;
    });
    TurDurumu.durak.value = _duraklar[i].ad;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _bitiyor || no != _yolNo) return;
    final kok = _kok.currentContext?.findRenderObject();
    if (kok is! RenderBox || !kok.hasSize) return;
    _boy = kok.size;
    final d = _duraklar[i];
    final yerler = [
      for (final h in d.hedef)
        if (TurHedef.yer(h, kok) case final r? when r.overlaps(Offset.zero & _boy))
          r.intersect(Offset.zero & _boy).inflate(5),
    ];
    // Bu ekranda olmayan bölüm (ör. yetkisi yok) atlanır.
    if (d.hedef.isNotEmpty && yerler.isEmpty) {
      unawaited(i + 1 < _duraklar.length ? _git(i + 1) : _bitir());
      return;
    }
    _tepkiKapat();
    setState(() {
      _i = i;
      _yazi = null;
      _eskiDelik = _delik;
      _delik = yerler;
    });
    _perde.forward(from: 0);
    final (x, ters) = _yerSec(yerler);
    _hedefX = x;
    _o.dinlenince(() {
      if (!mounted || no != _yolNo || _bitiyor) return;
      final yol = _o.yuruyus(x / _s, tersGoster: ters);
      _o.oynat(yol.isEmpty && d.ad != 'selam' ? const ['selam'] : yol);
      _varinca(i, no);
    });
  }

  /// Aura'nın duracağı x ve göstereceği yön (true: sola, null: göstermez).
  (double, bool?) _yerSec(List<Rect> l) {
    if (l.isEmpty) return (_boy.width * .36, null);
    final t = l.reduce((a, b) => a.expandToInclude(b));
    const pay = 118.0;
    if (l.length > 1 && t.width > _boy.width * .75) return (_boy.width * .6, false); // iki yana dağılmış
    if (_boy.width - t.right >= 300) return (t.right + pay, true);
    if (t.left >= 300) return (t.left - pay, false);
    return (_boy.width * .5, null);
  }

  /// Aura yerine varınca (ya da eliyle göstermeye başlayınca) balon açılır.
  void _varinca(int i, int no) {
    late VoidCallback dinle;
    dinle = () {
      if (!mounted || no != _yolNo || _bitiyor) return _o.removeListener(dinle);
      final v = _o.klip;
      final vardi =
          v == 'goster' ||
          v == 'dinlen' && _o.bos ||
          v == 'durgoster' && _o.sure > 1.1 ||
          v == 'dur' && _o.bos && _o.sure > .9 ||
          v == 'selam';
      if (!vardi) return;
      _o.removeListener(dinle);
      setState(() => _yazi = DateTime.now());
      if (_duraklar[i].ad == 'selam' || _duraklar[i].ad == 'son') _o.oynat(const ['selam']);
    };
    _o.addListener(dinle);
  }

  void _ileri() {
    if (_bitiyor || !_basladi) return;
    if (_i + 1 >= _duraklar.length) {
      unawaited(_bitir());
      return;
    }
    _o.cabuk();
    unawaited(_git(_i + 1));
  }

  Future<void> _bitir() async {
    if (_bitiyor) return;
    setState(() => _bitiyor = true);
    _tepkiKapat();
    await widget.s.setAyar('aura_tur', '1');
    await Future<void>.delayed(const Duration(milliseconds: 520));
    TurDurumu.ornek.value = null;
    widget.onBitti();
  }

  // ---------------- Şakalar ----------------

  Offset get _bas => Offset(_o.x * _s, _taban - 488 * _s);
  Rect get _govde => Rect.fromLTRB(_bas.dx - 62 * _s, _taban - 545 * _s, _bas.dx + 62 * _s, _taban);
  bool get _rahat => _tepki == null && _yazi != null && !_bitiyor && (_o.klip == 'dinlen' || _o.klip == 'tut');

  /// Fare Aura'nın yanında oyalanırsa tepki verir. Balondaki düğmelere giderken yanından geçmek
  /// sayılmaz; yoksa "İleri" tam basılacakken kaybolur.
  void _hareket(Offset p) {
    _fare = p;
    if (!_yakin) {
      _yeniGeldi = true;
      _oyalan?.cancel();
      _oyalan = null;
      return;
    }
    // Aura o an el sallıyor ya da yürüyorsa fare yanında durduğu sürece yeniden bakılır;
    // duran fare hareket olayı göndermez.
    _oyalan ??= Timer.periodic(const Duration(milliseconds: 350), (z) {
      if (mounted && _yakin) return _kovalama(_fare);
      z.cancel();
      _oyalan = null;
    });
  }

  /// Başının çevresi ya da gövdesinin yanı.
  bool get _yakin =>
      _fare.dy > _taban - 560 * _s && ((_fare - _bas).distance <= 105 * _s || _govde.inflate(40 * _s).contains(_fare));

  void _kovalama(Offset p) {
    if (_kovala >= 4 || !_yeniGeldi || !_rahat) return;
    // ignore: invalid_use_of_visible_for_testing_member
    if (!TurDurumu.sinamaBeklemesiz && DateTime.now().difference(_sonTepki) < const Duration(seconds: 2)) return;
    // Fare hangi taraftaysa oraya döner; klipte sağını kovalar.
    final solda = p.dx < _bas.dx;
    _kovala++;
    _yeniGeldi = false;
    final l = <String>[if (solda != _o.ters && _kovala != 4) 'cevir'];
    final gecikme = l.isEmpty ? 0.0 : AuraOynatici.donusSn;
    switch (_kovala) {
      case 1:
        _tepkiVer(
          [...l, 'sinek1'],
          7.3 + gecikme,
          [AuraSoz(gecikme + 1.0, 1.9, L.t('aura.kis')), AuraSoz(gecikme + 3.4, 2.6, L.t('aura.sinek_sandim'))],
        );
      case 2:
        _tepkiVer(
          [...l, 'sinek2'],
          6.2 + gecikme,
          [
            AuraSoz(gecikme + 1.15, 2.8, L.t('aura.uzak_tut'), L.t('aura.bir_sey')),
            AuraSoz(gecikme + 4.1, 1.7, L.t('aura.neyse')),
          ],
        );
      case 3:
        _tepkiVer([...l, 'sinek3'], 5.4 + gecikme, const []);
      case 4:
        _tepkiVer(
          const ['goster', 'tut', 'tut', 'tut', 'tut', 'indir'],
          8,
          [AuraSoz(.5, 7.2, L.t('aura.istemiyorsaniz'), L.t('aura.suraya'))],
        );
        setState(() => _dugme = true);
    }
  }

  void _tiklandi() {
    if (_bitiyor || _o.klip == 'dus' || _o.klip == 'parmak' || _tik >= 4) return;
    if (_o.klip == 'yuru' || _o.klip == 'kalk' || _o.klip.startsWith('dur')) return;
    _tik++;
    if (_tik == 1) {
      _tepkiVer(
        const ['dus'],
        6.3,
        [
          AuraSoz(.5, 1.3, L.t('aura.aaa')),
          AuraSoz(2.4, 2.3, L.t('aura.hey'), L.t('aura.tiklamadan')),
          AuraSoz(4.8, 1.4, L.t('aura.nerede')),
        ],
      );
    } else {
      _tepkiVer(const ['parmak'], 3.2, [AuraSoz(.3, 2.6, L.t('aura.bir_daha'), L.t('aura.gozum'))]);
    }
  }

  /// Sahte düğme: blöf ortaya çıkar, gerçek "Turu atla" gösterilir.
  void _blof() {
    setState(() => _dugme = false);
    _tepkiVer(const [], 5.2, [
      AuraSoz(.15, 2.4, L.t('aura.blof')),
      AuraSoz(2.7, 2.5, L.t('aura.saka', {'a': L.t('aura.atla')})),
    ]);
  }

  void _tepkiVer(List<String> klipler, double sn, List<AuraSoz> sozler) {
    _tepkiBit?.cancel();
    _o.oynat(klipler);
    setState(() {
      _dugme = false;
      _sozler = sozler;
      _tepki = DateTime.now();
    });
    _tepkiBit = Timer(Duration(milliseconds: (sn * 1000).round()), _tepkiKapat);
  }

  void _tepkiKapat() {
    _tepkiBit?.cancel();
    if (_tepki == null && !_dugme) return;
    // Yalnızca gerçek bir tepkiden sonra beklenir; durak değişince Aura fareye kapalı kalmaz.
    _sonTepki = DateTime.now();
    if (!mounted) return;
    setState(() {
      _tepki = null;
      _dugme = false;
      _sozler = const [];
    });
  }

  // ---------------- Çizim ----------------

  @override
  Widget build(BuildContext context) {
    final sonDurak = _i == _duraklar.length - 1;
    return AnimatedOpacity(
      opacity: _bitiyor || !_basladi ? 0 : 1,
      duration: const Duration(milliseconds: 420),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: (_) {},
        child: MouseRegion(
          onHover: (e) => _hareket(e.localPosition),
          onExit: (_) => _hareket(const Offset(-999, -999)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              if (_govde.contains(d.localPosition)) _tiklandi();
            },
            child: LayoutBuilder(
              key: _kok,
              builder: (context, k) {
                if (_boy != Size.zero && _boy != k.biggest && !_olculuyor) {
                  // Pencere boyu değişince yerler yeniden bulunur.
                  _olculuyor = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    if (mounted && !_bitiyor) await _git(_i);
                    _olculuyor = false;
                  });
                }
                return Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _perde,
                        builder:
                            (_, _) => CustomPaint(
                              painter: _PerdeRessam(_eskiDelik, _delik, Curves.easeInOut.transform(_perde.value)),
                            ),
                      ),
                    ),
                    if (_basladi)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(painter: AuraRessam(_o, _s, _taban), isComplex: true, willChange: true),
                          ),
                        ),
                      ),
                    if (_yazi != null) _balon(k.biggest, sonDurak),
                    if (_tepki != null)
                      for (final z in _sozler)
                        AuraSozBalonu(
                          key: ValueKey((_tepki, z.bas)),
                          soz: z,
                          bas: _tepki!,
                          x: _bas.dx,
                          alt: _boy.height - (_taban - 560 * _s),
                          genislik: k.maxWidth,
                        ),
                    if (_dugme) _sahteDugme(),
                    // Şaka sürerken de turdan çıkılabilsin.
                    PositionedDirectional(top: 18, end: 22, child: _KoseDugme('${L.t('aura.atla')}  ✕', onTap: _bitir)),
                    if (TurDurumu.ornek.value != null)
                      Positioned(
                        top: 18,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xE60B1F3A),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0x66E9B94E)),
                            ),
                            child: Text(
                              L.t('aura.ornek'),
                              style: const TextStyle(color: MR.altinAcik, fontSize: 12.5, fontWeight: FontWeight.w600),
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
      ),
    );
  }

  Widget _balon(Size b, bool son) {
    final ad = _duraklar[_i].ad;
    final g = min(430.0, b.width - 32);
    // Balon gösterilen yerin dışına doğru açılır.
    final sagda = _delik.isEmpty || _hedefX > _delik.first.center.dx;
    final sol = (_hedefX + (sagda ? -70 : 70 - g)).clamp(16.0, max(16.0, b.width - g - 16)).toDouble();
    final gorunur = _tepki == null || _sozler.isEmpty && !_dugme;
    return Positioned(
      key: ValueKey('tur-balon-$ad'),
      left: sol,
      width: g,
      bottom: b.height - (_taban - 560 * _s),
      child: IgnorePointer(
        ignoring: !gorunur,
        child: AnimatedOpacity(
          opacity: gorunur ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: TweenAnimationBuilder<double>(
            key: ValueKey(ad),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            builder:
                (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c)),
            child: CustomPaint(
              painter: _BalonRessam((_hedefX - sol).clamp(34.0, g - 34)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      L.t('aura.${ad}_b'),
                      style: const TextStyle(color: Color(0xFFA8700C), fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    _YazilanMetin(L.t('aura.${ad}_m'), key: ValueKey(ad)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (var j = 0; j < _duraklar.length; j++)
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: j == _i ? const Color(0xFFD69628) : const Color(0xFFC4CBD6),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!son)
                          TextButton(
                            onPressed: _bitir,
                            style: TextButton.styleFrom(foregroundColor: const Color(0xFF5A6B86)),
                            child: Text(L.t('aura.atla')),
                          ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: AltinDugme(L.t(son ? 'aura.basla' : 'aura.ileri'), yukseklik: 38, onTap: _ileri),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sahteDugme() {
    final yon = _o.ters ? -1 : 1;
    const g = 220.0;
    final x = (_bas.dx + yon * 230 * _s - g / 2).clamp(12.0, max(12.0, _boy.width - g - 12)).toDouble();
    return Positioned(
      left: x,
      width: g,
      top: _taban - 330 * _s,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: const Interval(.3, 1, curve: Curves.easeOutBack),
        builder: (_, v, c) => Transform.scale(scale: v, child: c),
        child: Center(
          child: Material(
            color: const Color(0xFFE24058),
            elevation: 8,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _blof,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                child: Text(
                  L.t('aura.sustur'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KoseDugme extends StatelessWidget {
  const _KoseDugme(this.metin, {required this.onTap});
  final String metin;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xE60B1F3A),
    shape: const StadiumBorder(side: BorderSide(color: Color(0x40FFFFFF))),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text(metin, style: const TextStyle(color: MR.yazi, fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
  );
}

/// Harf harf yazılan metin; yeri baştan ayrılır, balon büyüyüp küçülmez.
class _YazilanMetin extends StatelessWidget {
  const _YazilanMetin(this.metin, {super.key, this.hiza = TextAlign.start, this.stil});
  final String metin;
  final TextAlign hiza;
  final TextStyle? stil;
  @override
  Widget build(BuildContext context) {
    final h = metin.characters;
    final st = stil ?? const TextStyle(color: Color(0xFF0B1F3A), fontSize: 16, height: 1.35);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: h.length),
      duration: Duration(milliseconds: 24 * h.length),
      builder:
          (_, n, _) => Text.rich(
            TextSpan(
              children: [
                TextSpan(text: h.take(n).string),
                TextSpan(text: h.skip(n).string, style: const TextStyle(color: Colors.transparent)),
              ],
            ),
            textAlign: hiza,
            style: st,
          ),
    );
  }
}

/// Şakalardaki küçük balon: zamanı gelince açılır, süresi dolunca kapanır.
class AuraSozBalonu extends StatefulWidget {
  const AuraSozBalonu({
    super.key,
    required this.soz,
    required this.bas,
    required this.x,
    required this.alt,
    required this.genislik,
  });
  final AuraSoz soz;
  final DateTime bas;
  final double x, alt, genislik;
  @override
  State<AuraSozBalonu> createState() => _AuraSozBalonuState();
}

class _AuraSozBalonuState extends State<AuraSozBalonu> {
  bool _acik = false, _bitti = false;
  late final Timer _a, _k;

  @override
  void initState() {
    super.initState();
    _a = Timer(Duration(milliseconds: (widget.soz.bas * 1000).round()), () => setState(() => _acik = true));
    _k = Timer(
      Duration(milliseconds: ((widget.soz.bas + widget.soz.sure) * 1000).round()),
      () => setState(() => _bitti = true),
    );
  }

  @override
  void dispose() {
    _a.cancel();
    _k.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_acik) return const SizedBox.shrink();
    const enBuyuk = 460.0;
    final sol = (widget.x - enBuyuk / 2).clamp(12.0, max(12.0, widget.genislik - enBuyuk - 12)).toDouble();
    return Positioned(
      left: sol,
      width: enBuyuk,
      bottom: widget.alt,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _bitti ? 0 : 1,
          duration: const Duration(milliseconds: 180),
          child: Align(
            alignment: Alignment((widget.x - sol) / enBuyuk * 2 - 1, 1),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .8, end: 1),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              builder:
                  (_, v, c) => Opacity(
                    opacity: ((v - .8) * 6).clamp(0.0, 1.0),
                    child: Transform.scale(scale: v, alignment: Alignment.bottomCenter, child: c),
                  ),
              child: CustomPaint(
                painter: _BalonRessam(null, (widget.x - sol) / enBuyuk),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _YazilanMetin(
                        widget.soz.baslik,
                        hiza: TextAlign.center,
                        stil: const TextStyle(color: Color(0xFFA8700C), fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      if (widget.soz.metin.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            widget.soz.metin,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF0B1F3A), fontSize: 15.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BalonRessam extends CustomPainter {
  const _BalonRessam(this.uc, [this.oran = .5]);

  /// Kuyruğun ucu (soldan); null: genişliğin [oran] kadarında.
  final double? uc;
  final double oran;

  @override
  void paint(Canvas c, Size b) {
    final x = uc ?? (b.width * oran).clamp(34.0, max(34.0, b.width - 34)).toDouble();
    Path yol(double i) =>
        Path()
          ..addRRect(RRect.fromRectAndRadius((Offset.zero & b).deflate(i), Radius.circular(20 - i)))
          ..addPath(
            Path()
              ..moveTo(x - 15 + i, b.height - 3 - i)
              ..lineTo(x + 15 - i, b.height - 3 - i)
              ..lineTo(x, b.height + 24 - i * 1.8)
              ..close(),
            Offset.zero,
          );
    c.drawShadow(yol(0), Colors.black, 10, false);
    c.drawPath(yol(0), Paint()..color = const Color(0xFFE9B94E));
    c.drawPath(yol(2.5), Paint()..color = const Color(0xFFFFFCF3));
  }

  @override
  bool shouldRepaint(_BalonRessam o) => o.uc != uc || o.oran != oran;
}

class _PerdeRessam extends CustomPainter {
  const _PerdeRessam(this.eski, this.yeni, this.v);
  final List<Rect> eski, yeni;
  final double v;

  @override
  void paint(Canvas c, Size b) {
    final tam = Offset.zero & b;
    c.saveLayer(tam, Paint());
    c.drawRect(tam, Paint()..color = const Color(0xC2030A16));
    void del(List<Rect> l, double g) {
      if (g <= 0) return;
      for (final r in l) {
        c.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(18)),
          Paint()
            ..blendMode = BlendMode.dstOut
            ..color = Colors.black.withValues(alpha: g),
        );
      }
    }

    del(eski, 1 - v);
    del(yeni, v);
    c.restore();
    for (final r in yeni) {
      final k = RRect.fromRectAndRadius(r, const Radius.circular(18));
      c.drawRRect(
        k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0xFFF6CE6E).withValues(alpha: .5 * v)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      c.drawRRect(
        k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFF6CE6E).withValues(alpha: v),
      );
    }
  }

  @override
  bool shouldRepaint(_PerdeRessam o) => o.v != v || o.yeni != yeni || o.eski != eski;
}

class AuraRessam extends CustomPainter {
  AuraRessam(this.o, this.s, this.taban) : super(repaint: o);
  final AuraOynatici o;
  final double s, taban;

  Rect _kaynak(ui.Image r) => Offset.zero & Size(r.width.toDouble(), r.height.toDouble());
  Rect _yer(Rect kutu) => Rect.fromLTWH(kutu.left - 240, kutu.top - 605, kutu.width, kutu.height);

  /// Koyu ekranda kaybolmasın diye çevresinde hafif ışık.
  void _isik(Canvas c, ui.Image r, Rect kutu, double gorunur) {
    c.drawImageRect(
      r,
      _kaynak(r),
      _yer(kutu),
      Paint()
        ..color = Colors.white.withValues(alpha: .62 * gorunur)
        ..colorFilter = const ColorFilter.mode(Color(0xFFA8CCFF), BlendMode.srcIn)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20, tileMode: TileMode.decal),
    );
  }

  void _ciz(Canvas c, ui.Image r, Rect kutu, double gorunur) {
    c.drawImageRect(
      r,
      _kaynak(r),
      _yer(kutu),
      Paint()
        ..color = Colors.white.withValues(alpha: gorunur)
        ..filterQuality = FilterQuality.medium,
    );
  }

  @override
  void paint(Canvas c, Size b) {
    final k = o.kare;
    c.save();
    c.translate(o.x * s, taban);
    c.scale(o.ters ? -s : s, s);
    // Işık hep arkada kalır: geçişte eski karenin ışığı yeni karenin üstüne binerse Aura bir an parlar.
    if (k != null) {
      _isik(c, k, o.kareKutusu, 1);
    } else if (o.eski case final e?) {
      _isik(c, e, o.eskiKutusu, o.eskiGorunur);
    }
    if (k != null) _ciz(c, k, o.kareKutusu, 1);
    if (o.eski case final e?) _ciz(c, e, o.eskiKutusu, o.eskiGorunur);
    c.restore();
  }

  @override
  bool shouldRepaint(AuraRessam e) => e.s != s || e.taban != taban;
}
