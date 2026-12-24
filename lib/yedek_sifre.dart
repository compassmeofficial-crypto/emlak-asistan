import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' hide Digest;

/// Yedek dosyasını (.compass) şifreler/çözer: AES-256-CTR + HMAC-SHA256.
///
/// Düzen: "COMPASS" + 0x01 (8 bayt) | tuz (16) | iv (16) | şifreli veri | hmac (32).
/// Anahtar derlemede GitHub Secret'tan gelir (--dart-define=YEDEK_ANAHTARI).
/// Bu değer değişirse eski .compass yedekleri açılamaz.
class YedekSifre {
  static const uzanti = 'compass';
  static const _gizliDerleme = String.fromEnvironment('YEDEK_ANAHTARI');
  static final _imza = Uint8List.fromList([...ascii.encode('COMPASS'), 1]);
  static const _parca = 1 << 20;

  /// Testler için; boşsa derlemedeki değer kullanılır.
  static String? testGizli;

  static String get _gizli => testGizli ?? _gizliDerleme;

  /// Anahtar yoksa (yerel/test derlemesi) yedek düz zip olarak kalır.
  static bool get anahtarVar => _gizli.isNotEmpty;

  static Future<bool> sifreliMi(File f) async {
    final r = await f.open();
    try {
      final b = await r.read(_imza.length);
      if (b.length != _imza.length) return false;
      for (var i = 0; i < b.length; i++) {
        if (b[i] != _imza[i]) return false;
      }
      return true;
    } finally {
      await r.close();
    }
  }

  static (Uint8List, Uint8List) _anahtarlar(Uint8List tuz) {
    final ana = sha256.convert(utf8.encode(_gizli)).bytes;
    List<int> tur(String ad) => Hmac(sha256, ana).convert([...ascii.encode(ad), ...tuz]).bytes;
    return (Uint8List.fromList(tur('sifre')), Uint8List.fromList(tur('imza')));
  }

  static Uint8List _rastgele(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }

  static StreamCipher _ctr(Uint8List anahtar, Uint8List iv) =>
      CTRStreamCipher(AESEngine())..init(true, ParametersWithIV(KeyParameter(anahtar), iv));

  /// [girdi] (zip) dosyasını şifreleyip [cikti]ya yazar.
  static Future<void> sifrele(File girdi, File cikti) async {
    if (!anahtarVar) throw StateError('YEDEK_ANAHTARI yok');
    final tuz = _rastgele(16), iv = _rastgele(16);
    final (sk, ik) = _anahtarlar(tuz);
    final ctr = _ctr(sk, iv);
    final ozet = _Toplayici();
    final mac = Hmac(sha256, ik).startChunkedConversion(ozet);
    final bas = Uint8List.fromList([..._imza, ...tuz, ...iv]);
    final oku = await girdi.open();
    final yaz = await cikti.open(mode: FileMode.write);
    try {
      await yaz.writeFrom(bas);
      mac.add(bas);
      while (true) {
        final b = await oku.read(_parca);
        if (b.isEmpty) break;
        final s = ctr.process(b);
        await yaz.writeFrom(s);
        mac.add(s);
      }
      mac.close();
      await yaz.writeFrom(ozet.deger!.bytes);
    } finally {
      await oku.close();
      await yaz.close();
    }
  }

  /// [girdi] (.compass) dosyasını çözüp [cikti]ya (zip) yazar.
  /// Anahtar uymuyorsa ya da dosya bozuksa [FormatException] atar.
  static Future<void> coz(File girdi, File cikti, {required String hataMetni}) async {
    if (!anahtarVar) throw FormatException(hataMetni);
    final boy = await girdi.length();
    const bas = 8 + 16 + 16;
    if (boy < bas + 32) throw FormatException(hataMetni);
    final oku = await girdi.open();
    try {
      final b = await oku.read(bas);
      final tuz = b.sublist(8, 24), iv = b.sublist(24, 40);
      final (sk, ik) = _anahtarlar(tuz);

      // Önce imza doğrulanır; uymazsa hiçbir şey yazılmaz.
      final ozet = _Toplayici();
      final mac = Hmac(sha256, ik).startChunkedConversion(ozet);
      mac.add(b);
      var kalan = boy - bas - 32;
      while (kalan > 0) {
        final p = await oku.read(min(_parca, kalan));
        if (p.isEmpty) throw FormatException(hataMetni);
        mac.add(p);
        kalan -= p.length;
      }
      mac.close();
      final beklenen = await oku.read(32);
      final h = ozet.deger!.bytes;
      var fark = beklenen.length ^ h.length;
      for (var i = 0; i < min(h.length, beklenen.length); i++) {
        fark |= h[i] ^ beklenen[i];
      }
      if (fark != 0) throw FormatException(hataMetni);

      final ctr = _ctr(sk, iv);
      await oku.setPosition(bas);
      final yaz = await cikti.open(mode: FileMode.write);
      try {
        kalan = boy - bas - 32;
        while (kalan > 0) {
          final p = await oku.read(min(_parca, kalan));
          await yaz.writeFrom(ctr.process(p));
          kalan -= p.length;
        }
      } finally {
        await yaz.close();
      }
    } finally {
      await oku.close();
    }
  }
}

class _Toplayici implements Sink<Digest> {
  Digest? deger;
  @override
  void add(Digest data) => deger = data;
  @override
  void close() {}
}
