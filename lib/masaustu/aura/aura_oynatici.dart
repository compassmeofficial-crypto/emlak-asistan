import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../gunluk.dart';

/// Bir klibin kare sayısı ve 480×640'lık sahnedeki yeri (baş x = 240, ayak y = 605).
class KlipBilgisi {
  const KlipBilgisi(this.adet, this.kutu);
  final int adet;
  final ui.Rect kutu;
}

/// Çözülmüş kareleri önden hazırlayan klip.
class _Klip {
  _Klip(this.ad, this.bilgi) {
    _ac();
  }
  final String ad;
  final KlipBilgisi bilgi;
  ui.Codec? _codec;
  final _hazir = Queue<ui.Image>();
  int _cozulen = 0, sira = 0;
  bool _calisiyor = false, _bitti = false;
  static const _onden = 14;

  Future<void> _ac() async {
    try {
      final b = await rootBundle.load('assets/aura/$ad.webp');
      final c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      if (_bitti) return c.dispose();
      _codec = c;
      _doldur();
    } catch (e) {
      Gunluk.yaz('AURA klibi açılamadı $ad HATA $e');
    }
  }

  Future<void> _doldur() async {
    if (_calisiyor || _codec == null) return;
    _calisiyor = true;
    try {
      while (!_bitti && _hazir.length < _onden && _cozulen < bilgi.adet) {
        final k = await _codec!.getNextFrame();
        if (_bitti) {
          k.image.dispose();
          break;
        }
        _cozulen++;
        _hazir.add(k.image);
      }
    } finally {
      _calisiyor = false;
    }
  }

  /// [hedef] numaralı kareye kadar ilerler; kare hazır değilse hazır olanda kalır.
  ui.Image? ilerle(int hedef) {
    ui.Image? son;
    while (sira <= hedef && _hazir.isNotEmpty) {
      son?.dispose();
      son = _hazir.removeFirst();
      sira++;
    }
    unawaited(_doldur());
    return son;
  }

  bool get tukendi => sira >= bilgi.adet;

  void kapat() {
    _bitti = true;
    while (_hazir.isNotEmpty) {
      _hazir.removeFirst().dispose();
    }
    _codec?.dispose();
    _codec = null;
  }
}

/// Aura'nın hareketleri. Her klip aynı duruşta (eli belinde) başlayıp bittiği için arka arkaya kesintisiz oynar.
/// Konum (x) ve yön (ters: sola dönük) burada tutulur; yürüyüş hızı adımlarına uyar, ayağı kaymaz.
class AuraOynatici extends ChangeNotifier {
  AuraOynatici(TickerProvider v) {
    _t = v.createTicker(_adim);
    sinamaSon = this;
  }
  @visibleForTesting
  static AuraOynatici? sinamaSon;
  late final Ticker _t;
  static const fps = 60.0;

  /// Yürürken bir saniyede gidilen yol (sahne birimi).
  static const adimHizi = 175.0;

  /// "cevir" klibinin süresi (saniye): elini indirir, döner, öbür elini beline koyar.
  static const donusSn = 1.0;

  static Map<String, KlipBilgisi>? _bilgi;
  static Future<Map<String, KlipBilgisi>> bilgiler() async {
    if (_bilgi != null) return _bilgi!;
    final j = jsonDecode(await rootBundle.loadString('assets/aura/klipler.json')) as Map<String, dynamic>;
    return _bilgi = {
      for (final e in j.entries)
        e.key: KlipBilgisi(
          (e.value[0] as num).toInt(),
          ui.Rect.fromLTWH(
            (e.value[1] as num).toDouble(),
            (e.value[2] as num).toDouble(),
            (e.value[3] as num).toDouble(),
            (e.value[4] as num).toDouble(),
          ),
        ),
    };
  }

  Map<String, KlipBilgisi> _b = const {};
  _Klip? _simdi, _sonraki;
  final _kuyruk = Queue<String>();

  ui.Image? kare;
  ui.Rect kareKutusu = ui.Rect.zero;

  /// Ayaklarının ekrandaki yeri (sahne birimi, ölçeklenmemiş).
  double x = 0;
  bool ters = false;

  /// Oynayan klip ve başlayalı geçen süre (saniye).
  String get klip => _simdi?.ad ?? '';
  double sure = 0;
  double _hiz = 1;
  double _yolHiz = 0;
  Duration _once = Duration.zero;
  bool _kapandi = false;

  Future<void> hazirla() async {
    _b = await bilgiler();
    if (!_kapandi && !_t.isActive) _t.start();
  }

  /// Kuyruktakileri bırakır, şimdiki klip biter bitmez [l] oynar. Dinlenirken hemen başlar.
  void oynat(List<String> l) {
    _kuyruk
      ..clear()
      ..addAll(l);
    _sonraki?.kapat();
    _sonraki = null;
    // Yarım kalan hareket önce duruşa döner: yürüyorsa durur, eli havadaysa indirir.
    final ilk = l.firstOrNull;
    if ((klip == 'yuru' || klip == 'kalk') && ilk != 'yuru' && ilk != 'dur' && ilk != 'durgoster') {
      _kuyruk.addFirst('dur');
    } else if ((klip == 'goster' || klip == 'durgoster' || klip == 'tut') && ilk != 'tut' && ilk != 'indir') {
      _kuyruk.addFirst('indir');
    }
    // Dinlenirken ve işaret ederken neredeyse kıpırdamaz; klibin bitmesi beklenmez, yumuşakça geçilir.
    _kes = klip == 'dinlen' || klip == 'tut';
    _hazirSonraki();
  }

  bool _kes = false;
  VoidCallback? _dinlenince;

  /// Aura duruşuna dönüp dinlenmeye başlayınca [f] çağrılır.
  void dinlenince(VoidCallback f) {
    if (klip == 'dinlen' && !_kes) return f();
    _dinlenince = f;
    if (_kuyruk.isNotEmpty || _sonraki != null || klip == 'tut') oynat(const []);
  }

  /// Yumuşak geçişte altta kalan eski kare ve görünürlüğü.
  ui.Image? eski;
  ui.Rect eskiKutusu = ui.Rect.zero;
  double get eskiGorunur => eski == null ? 0 : (1 - _gecis / .14).clamp(0.0, 1.0);
  double _gecis = 0;

  /// İstenen hareketlerin hepsi başladı; sırada yalnızca dinlenme var.
  bool get bos => _kuyruk.isEmpty && (_sonraki == null || _sonraki!.ad == 'dinlen');

  /// Şimdiki klibi hızlandırır (kullanıcı beklemesin).
  void cabuk() => _hiz = _hiz < 1.7 ? 1.7 : _hiz;

  void _hazirSonraki() {
    if (_sonraki != null || _b.isEmpty) return;
    final ad = _kuyruk.isNotEmpty ? _kuyruk.removeFirst() : 'dinlen';
    _sonraki = _Klip(ad, _b[ad]!);
  }

  void _adim(Duration t) {
    final dt = ((t - _once).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _once = t;
    if (_b.isEmpty) return;
    if (_simdi == null) {
      _hazirSonraki();
      if (_sonraki == null || _sonraki!._hazir.isEmpty) return;
      _gec();
    }
    if (eski != null && (_gecis += dt) >= .14) {
      eski!.dispose();
      eski = null;
    }
    if (_kes) {
      _hazirSonraki();
      if (_sonraki != null && _sonraki!._hazir.isNotEmpty) {
        _kes = false;
        eski?.dispose();
        eski = kare;
        eskiKutusu = kareKutusu;
        kare = null;
        _gecis = 0;
        _gec();
      }
    }
    final k = _simdi!;
    final onceki = sure;
    sure += dt * _hiz;
    final hedef = (sure * fps).floor();
    if (k.tukendi && hedef >= k.bilgi.adet) {
      _hazirSonraki();
      final s = _sonraki;
      // Sonraki klip hazır değilse son karede beklenir, atlama olmaz.
      if (s != null && s._hazir.isNotEmpty) {
        _gec();
      } else {
        sure = onceki;
      }
    } else {
      final g = k.ilerle(hedef);
      if (g != null) {
        kare?.dispose();
        kare = g;
        kareKutusu = k.bilgi.kutu;
      } else if (!k.tukendi && k.sira <= hedef) {
        sure = onceki; // kare yetişmedi
      }
    }
    _yurut(dt);
    if (_simdi!.bilgi.adet - _simdi!.sira < 40) _hazirSonraki();
    notifyListeners();
  }

  void _gec() {
    final biten = _simdi?.ad;
    _simdi?.kapat();
    // Dönüş klibinin sonunda Aura aynadaki hâline gelir.
    if (biten == 'cevir') ters = !ters;
    if ((biten == 'yuru' || biten == 'kalk') && _sonraki!.ad.startsWith('dur')) {
      // "dur" klibinde baş sahnenin 44 birim gerisinden başlar.
      x += (ters ? -1 : 1) * 44;
    }
    _simdi = _sonraki;
    _sonraki = null;
    sure = 0;
    _hiz = 1;
    final g = _simdi!.ilerle(0);
    if (g != null) {
      kare?.dispose();
      kare = g;
      kareKutusu = _simdi!.bilgi.kutu;
    }
    if (klip == 'dinlen') {
      final f = _dinlenince;
      _dinlenince = null;
      f?.call();
    }
  }

  void _yurut(double dt) {
    final yon = ters ? -1.0 : 1.0;
    final s = sure;
    switch (klip) {
      case 'yuru':
        x += yon * _yolHiz * dt * _hiz;
      case 'kalk':
        // Dönerken yavaşça ilerlemeye başlar.
        final son = _simdi!.bilgi.adet / fps;
        final u = ((s - son + .4) / .4).clamp(0.0, 1.0);
        x += yon * _yolHiz * u * dt * _hiz;
      case 'dur' || 'durgoster':
        final u = (1 - s / .3).clamp(0.0, 1.0);
        x += yon * _yolHiz * u * dt * _hiz;
    }
  }

  /// [hedef]'e yürümek için gereken klipler; dönüş, adım sayısı ve hız ayarlanır.
  List<String> yuruyus(double hedef, {bool? tersGoster}) {
    final uzak = hedef - x;
    final tersGerek = uzak < 0;
    final l = <String>[];
    if (uzak.abs() > 130) {
      if (tersGerek != ters) l.add('cevir');
      const kalkPay = .2, durPay = .15; // hız × süre olarak kalkış ve duruştaki yol
      final tur = _b['yuru']!.adet / fps;
      final yol = uzak.abs() - 44;
      final n = ((yol / adimHizi - kalkPay - durPay) / tur).round().clamp(1, 20);
      _yolHiz = yol / (n * tur + kalkPay + durPay);
      l
        ..add('kalk')
        ..addAll(List.filled(n, 'yuru'));
      if (tersGoster != null && tersGoster == tersGerek) return l..addAll(['durgoster', 'tut', 'indir']);
      l.add('dur');
      if (tersGoster != null) l.addAll(['cevir', 'goster', 'tut', 'indir']);
    } else if (tersGoster != null) {
      if (tersGoster != ters) l.add('cevir');
      l.addAll(['goster', 'tut', 'indir']);
    }
    return l;
  }

  @override
  void dispose() {
    _kapandi = true;
    if (sinamaSon == this) sinamaSon = null;
    _t.dispose();
    _simdi?.kapat();
    _sonraki?.kapat();
    kare?.dispose();
    eski?.dispose();
    kare = eski = null;
    super.dispose();
  }
}
