import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../app_state.dart';
import '../../tel/tel_esitleyici.dart';

/// Karekodun anahtarı: yalnızca yeni telefon eşleştirmeye yarar, kayıtlara ulaştırmaz.
/// Tek kullanımlıktır ve en çok [omur] yaşar; tarayıcı geçmişinde, kamera geçmişinde ya da ekran
/// görüntüsünde kalan karekod sonradan işe yaramasın diye. Diske yazılmaz.
class EslesmeKodu {
  EslesmeKodu([DateTime Function()? saat]) : _saat = saat ?? DateTime.now {
    yenile();
  }

  static const omur = Duration(minutes: 10);
  final DateTime Function() _saat;
  late String kod;
  late DateTime _an;

  /// Bilgisayarın saati geri alınırsa da ömrü uzamaz.
  bool get eskidi {
    final gecen = _saat().difference(_an);
    return gecen.isNegative || gecen >= omur;
  }

  bool gecerli(String k) => k.isNotEmpty && k == kod && !eskidi;

  void yenile() {
    kod = TelEsitleyici.yeniUuid();
    _an = _saat();
  }
}

/// Yanlış bilgiyle eşleşme denemelerini sayar: [azami] denemeden sonra eşleştirme [bekleme] kadar durur.
/// Program kilitlenmez, eşleşmiş telefonlar eşitlemeye devam eder.
class DenemeSiniri {
  DenemeSiniri([DateTime Function()? saat]) : _saat = saat ?? DateTime.now;

  static const azami = 5;
  static const pencere = Duration(minutes: 10);
  static const bekleme = Duration(minutes: 5);
  final DateTime Function() _saat;
  final _yanlislar = <DateTime>[];
  DateTime? _basladi;

  /// Eşleştirmenin açılmasına kalan süre; durmamışsa null.
  Duration? get kalan {
    final b = _basladi;
    if (b == null) return null;
    final gecen = _saat().difference(b);
    if (gecen.isNegative || gecen >= bekleme) return null;
    return bekleme - gecen;
  }

  /// Bir yanlış deneme ekler; bu denemeyle sınıra ulaşıldıysa true.
  bool yanlis() {
    final simdi = _saat();
    _yanlislar
      ..removeWhere((z) => simdi.difference(z).abs() >= pencere)
      ..add(simdi);
    if (_yanlislar.length < azami) return false;
    _yanlislar.clear();
    _basladi = simdi;
    return true;
  }

  void sifirla() {
    _yanlislar.clear();
    _basladi = null;
  }
}

/// İki tarafta da onaylanmış telefonlar. Her telefonun kendi anahtarı vardır; anahtarın kendisi değil özeti
/// saklanır. `tel_anahtar` değişince (ofise katılma, yedekten geri yükleme) hepsi geçersiz olur.
class TelCihazlar {
  TelCihazlar(this._s);
  static const _ad = 'tel_cihazlar';
  final AppState _s;

  String get taban => TelSabit.taban(_s.ayar['tel_anahtar'] ?? '');

  static String _gizle(String anahtar) => sha256.convert(utf8.encode('cihaz:$anahtar')).toString();

  static Map<String, Object?> _kayit(String anahtar) => {'h': _gizle(anahtar), 'o': TelSabit.anahtarOzeti(anahtar)};

  Map<String, dynamic> _oku() {
    try {
      final j = jsonDecode(_s.ayar[_ad] ?? '');
      if (j is Map && j['taban'] == taban && j['l'] is Map) return Map<String, dynamic>.from(j);
    } catch (_) {
      // Hiç yazılmamış ya da bozuk: kayıtlı telefon yok sayılır, yeniden eşleşir.
    }
    return {'taban': taban, 'l': <String, dynamic>{}};
  }

  /// Bu bilgisayarla eşleşmiş bir telefon var mı?
  bool get varMi {
    final j = _oku();
    return (j['l'] as Map).isNotEmpty || j['bos'] != null;
  }

  Future<void> _yaz(Map<String, dynamic> j) => _s.setAyar(_ad, jsonEncode(j));

  /// Oku-değiştir-yaz adımları sırayla: aynı anda gelen iki istek birbirinin kaydını silmesin.
  Future<void> _sira = Future.value();
  Future<T> _sirayla<T>(Future<T> Function() f) {
    final son = _sira.then((_) => f());
    _sira = son.then((_) {}, onError: (_) {});
    return son;
  }

  /// 36 ve öncesinde her telefon karekodun sabit anahtarını kullanıyordu. O telefonlar aynı anahtarla
  /// çalışmaya devam eder, ama yalnızca kendileri: [taninan] eşitleme geçmişi olan telefonların kimlikleri.
  Future<void> gecis(List<String> taninan) async {
    if ((_s.ayar[_ad] ?? '').isNotEmpty) return;
    final eski = _s.ayar['tel_anahtar'] ?? '';
    await _yaz({
      'taban': taban,
      'l': {
        for (final c in taninan) c: {'k': [_kayit(eski)], 'ip': ''},
      },
      // Eşleşmiş ama hiç kaydı olmayan telefonun kimliği bilinmiyor: eski anahtarla ilk gelen odur.
      if (taninan.isEmpty && (_s.ayar['tel_son'] ?? '').isNotEmpty) 'bos': _kayit(eski),
    });
  }

  /// Onaylanan telefon. Önceki anahtarı, yenisi ilk kez kullanılana kadar geçer: cevap yolda kaybolursa
  /// telefon dışarıda kalmasın.
  Future<void> ekle(String cihaz, String anahtar, String ip) => _sirayla(() async {
    final j = _oku();
    final l = j['l'] as Map;
    final onceki = ((l[cihaz] as Map?)?['k'] as List?) ?? const [];
    l[cihaz] = {'k': [_kayit(anahtar), ...onceki.take(1)], 'ip': ip};
    j.remove('bos');
    await _yaz(j);
  });

  Future<bool> tanir(String cihaz, String anahtar, String ip) => _sirayla(() async {
    if (cihaz.isEmpty || anahtar.isEmpty) return false;
    final j = _oku();
    final l = j['l'] as Map;
    final h = _gizle(anahtar);
    final c = l[cihaz] as Map?;
    if (c == null) {
      if ((j['bos'] as Map?)?['h'] != h) return false;
      l[cihaz] = {'k': [_kayit(anahtar)], 'ip': ip};
      j.remove('bos');
      await _yaz(j);
      return true;
    }
    final k = c['k'] as List;
    if (!k.any((x) => (x as Map)['h'] == h)) return false;
    final yeniKullanildi = k.length > 1 && (k.first as Map)['h'] == h;
    if (yeniKullanildi || c['ip'] != ip) {
      l[cihaz] = {'k': yeniKullanildi ? [k.first] : k, 'ip': ip};
      await _yaz(j);
    }
    return true;
  });

  Iterable<Map> _hepsi() sync* {
    final j = _oku();
    for (final c in (j['l'] as Map).values) {
      yield* ((c as Map)['k'] as List).cast<Map>();
    }
    if (j['bos'] case final Map b) yield b;
  }

  bool ozetVar(String ozet) => _hepsi().any((x) => x['o'] == ozet);

  /// Eski telefon sürümü hangi bilgisayarı aradığını söylemez, yalnızca gelen özeti kendininkiyle karşılaştırır.
  /// Adresinden tanınır; tanınmıyorsa henüz bağlanmamış eski telefon sayılır. İkisi de değilse null.
  String? eskiTelefonOzeti(String ip) {
    final l = (_oku()['l'] as Map).values.cast<Map>();
    for (final c in l) {
      if (c['ip'] == ip) return ((c['k'] as List).first as Map)['o'] as String;
    }
    for (final c in l) {
      if (c['ip'] == '') return ((c['k'] as List).first as Map)['o'] as String;
    }
    return ((_oku()['bos'] as Map?)?['o']) as String?;
  }
}

/// Bilgileri tutmayan bir telefon eşleşmek istedi: hiçbir veri verilmedi, bilgisayarda uyarı gösterilir.
class YanlisDeneme {
  const YanlisDeneme({required this.telefon, required this.ip, this.durdu = false});
  final String telefon, ip;

  /// Bu denemeyle sınıra ulaşıldı, eşleştirme bir süre durdu.
  final bool durdu;
}
