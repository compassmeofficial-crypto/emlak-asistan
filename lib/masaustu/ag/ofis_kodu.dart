import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../app_state.dart';
import '../giris.dart' show Giris;
import '../tel/eslesme_anahtari.dart' show DenemeSiniri;

/// Ofisin iki kodu. Ofis kodu danışmana verilir, yalnızca katılma isteği gönderir. Yönetici kodu kimseye verilmez:
/// ana makineyi taşır ve unutulan parolayı yeniler; programda yalnızca özeti saklanır, sonradan gösterilemez.
///
/// Kod ağdan hiç geçmez. Bağlanan taraf kodu bildiğini, ana makinenin sertifikasına bağlı bir özetle kanıtlar;
/// ana makine de aynı şekilde kendini kanıtlamadan ad ve parola özeti gönderilmez. Araya giren bilgisayarın
/// sertifikası farklı olacağı için kanıt orada geçersizdir.
class OfisKodu {
  static const _harfler = 'ABCDEFGHJKMNPQRTUVWXYZ2346789'; // karışan harf ve rakam yok (0/O, 1/I/L, 5/S)

  static String uret(int dortlu) {
    final r = Random.secure();
    return [
      for (var i = 0; i < dortlu; i++) [for (var j = 0; j < 4; j++) _harfler[r.nextInt(_harfler.length)]].join(),
    ].join('-');
  }

  /// Boşluk, tire ve küçük harf fark etmez.
  static String duz(String kod) => kod.replaceAll(RegExp(r'[\s\-–—]'), '').replaceAll('ı', 'i').toUpperCase();

  static String ofis(AppState s) => s.ayar['ofis_kodu'] ?? '';
  static bool yoneticiVar(AppState s) => (s.ayar['yonetici_kod_ozet'] ?? '').isNotEmpty;

  static Future<String> ofisYenile(AppState s) async {
    final k = uret(3); // 8 karakterlik kod, yakalanan bir kanıttan çevrim dışı denenebiliyordu
    await s.setAyar('ofis_kod_tuz', Giris.tuzUret());
    await s.setAyar('ofis_kodu', k);
    return k;
  }

  /// Yeni yönetici kodu; eskisi geçersiz olur.
  static Future<String> yoneticiYenile(AppState s) async {
    final k = uret(3), tuz = Giris.tuzUret();
    await s.setAyar('yonetici_kod_tuz', tuz);
    await s.setAyar('yonetici_kod_ozet', Giris.ozet(duz(k), tuz));
    return k;
  }

  static bool yoneticiDogru(AppState s, String kod) =>
      yoneticiVar(s) && Giris.ozet(duz(kod), s.ayar['yonetici_kod_tuz'] ?? '') == s.ayar['yonetici_kod_ozet'];

  /// [tur]: ofis | yonetici. Kod yoksa null.
  static ({String tuz, String ozet})? gizli(AppState s, String tur) {
    if (tur == 'yonetici') {
      return yoneticiVar(s) ? (tuz: s.ayar['yonetici_kod_tuz'] ?? '', ozet: s.ayar['yonetici_kod_ozet']!) : null;
    }
    if (tur != 'ofis' || ofis(s).isEmpty) return null;
    final tuz = s.ayar['ofis_kod_tuz'] ?? '';
    return (tuz: tuz, ozet: Giris.ozet(duz(ofis(s)), tuz));
  }

  static String kanit(String ozet, String taraf, String tur, String istemci, String ana, String iz) =>
      base64Url.encode(
        Hmac(sha256, utf8.encode(ozet)).convert(utf8.encode([taraf, tur, istemci, ana, iz].join('|'))).bytes,
      );

  static bool esit(String a, String b) {
    if (a.length != b.length) return false;
    var f = 0;
    for (var i = 0; i < a.length; i++) {
      f |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return f == 0;
  }
}

/// Ana makinede kod denetimi: tek kullanımlık sorular, kanıtlananlara kısa süreli izin, yanlış deneme sınırı.
class KodDenetimi {
  KodDenetimi(this.gizli, {DateTime Function()? saat})
    : _saat = saat ?? DateTime.now,
      _sinir = {'ofis': DenemeSiniri(saat), 'yonetici': DenemeSiniri(saat)};

  static const sure = Duration(minutes: 2);
  static const _azami = 40;
  final ({String tuz, String ozet})? Function(String tur) gizli;
  final DateTime Function() _saat;
  final Map<String, DenemeSiniri> _sinir;
  final _sorular = <String, ({String tur, String istemci, DateTime zaman})>{};
  final _izinler = <String, ({String tur, DateTime zaman})>{};

  Duration? kalan(String tur) => _sinir[tur]?.kalan;

  void _eskiler() {
    final t = _saat();
    _sorular.removeWhere((_, v) => t.difference(v.zaman).abs() > sure);
    _izinler.removeWhere((_, v) => t.difference(v.zaman).abs() > sure);
  }

  Map<String, Object?>? sor(String tur, String istemci) {
    _eskiler();
    final g = gizli(tur);
    if (g == null || istemci.length < 16 || istemci.length > 64 || _sorular.length >= _azami) return null;
    final n = Giris.tuzUret();
    _sorular[n] = (tur: tur, istemci: istemci, zaman: _saat());
    return {'tuz': g.tuz, 'soru': n};
  }

  /// Kanıt doğruysa ana makinenin kendi kanıtı ve işlem izni; yanlışsa null.
  Map<String, Object?>? dogrula(String soru, String kanit, String iz) {
    _eskiler();
    final s = _sorular.remove(soru);
    final g = s == null ? null : gizli(s.tur);
    if (s == null || g == null || kalan(s.tur) != null) return null;
    if (!OfisKodu.esit(kanit, OfisKodu.kanit(g.ozet, 'baglanan', s.tur, s.istemci, soru, iz))) {
      _sinir[s.tur]!.yanlis();
      return null;
    }
    _sinir[s.tur]!.sifirla();
    final izin = Giris.tuzUret() + Giris.tuzUret();
    _izinler[izin] = (tur: s.tur, zaman: _saat());
    return {'kanit': OfisKodu.kanit(g.ozet, 'ana', s.tur, s.istemci, soru, iz), 'izin': izin};
  }

  /// İzni kullanır (bir kez).
  bool izinKullan(Object? izin, String tur) {
    _eskiler();
    final i = _izinler[izin];
    if (i == null || i.tur != tur) return false;
    _izinler.remove(izin);
    return true;
  }
}

/// Ofise katılmak isteyen danışman.
class KatilmaIstegi {
  const KatilmaIstegi({
    required this.no,
    required this.kullanici,
    required this.ad,
    required this.cihazAd,
    required this.zaman,
  });
  final int no;
  final String kullanici, ad, cihazAd;
  final DateTime zaman;

  static KatilmaIstegi satirdan(Map<String, Object?> r) => KatilmaIstegi(
    no: (r['no'] as num).toInt(),
    kullanici: r['kullanici'] as String? ?? '',
    ad: r['ad'] as String? ?? '',
    cihazAd: r['cihaz_ad'] as String? ?? '',
    zaman: DateTime.fromMillisecondsSinceEpoch((r['zaman'] as num?)?.toInt() ?? 0),
  );
  Map<String, Object?> toJson() => {
    'no': no,
    'kullanici': kullanici,
    'ad': ad,
    'cihaz_ad': cihazAd,
    'zaman': zaman.millisecondsSinceEpoch,
  };
}
