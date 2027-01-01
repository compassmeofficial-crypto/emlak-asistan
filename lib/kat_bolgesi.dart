import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' show NumberFormat;

import 'gunluk.dart';
import 'ilce_bul.dart';
import 'kfe_yukle.dart';
import 'l10n.dart';

/// Bir yerde 5. kattan manzara gösterilsin mi?
enum KatDurumu {
  /// Çevredeki binalar yüksek: kendiliğinden gösterilir.
  yuksek,

  /// Alçak görünüyor ya da bilinmiyor: kullanıcı isterse açar.
  belirsiz,

  /// İmar planı 2 katla sınırlı ilçe: hiç gösterilmez.
  sinirli,
}

/// Çevresi yüksek binalı yerler (tool/kat_bolgesi.py). Kat izni bilgisi değildir: izin parsel parsel imar planında yazar.
class KatBolgesi {
  KatBolgesi(this._bit, this._ilceler);
  final Uint8List _bit;
  final IlceVeri? _ilceler;

  static const _g = 35.7, _b = 25.5, _hucre = 400, _en = 7800, _boy = 2640;

  static Future<KatBolgesi>? _hazir;
  static Future<KatBolgesi> yukle() => _hazir ??= () async {
        var bit = Uint8List(0);
        IlceVeri? ilceler;
        try {
          final v = await rootBundle.load('assets/data/kat.bin.gz');
          bit = Uint8List.fromList(gzip.decode(v.buffer.asUint8List(v.offsetInBytes, v.lengthInBytes)));
          ilceler = await ilceYukle();
        } catch (e) {
          Gunluk.yaz('KAT BÖLGESİ okunamadı: $e');
        }
        return KatBolgesi(bit, ilceler);
      }();

  /// Hesabın bakış yüksekliği (tool/manzara.py KAT): 2. kat 4,5 m, 5. kat 13,5 m. Ekranda kat değil metre yazar,
  /// yoksa binanın kat sayısı ya da kat izni sanılıyor.
  static String metre(int kat) => (NumberFormat.decimalPattern(L.intlYerel)..minimumFractionDigits = 1).format(kat * 3 - 1.5);

  KatDurumu durum(double e, double b) {
    if (_bodrum(e, b)) return KatDurumu.sinirli;
    final y = ((e - _g) * _hucre).floor(), x = ((b - _b) * _hucre).floor();
    if (y < 0 || y >= _boy || x < 0 || x >= _en) return KatDurumu.belirsiz;
    final i = y * (_en ~/ 8) + (x >> 3);
    return i < _bit.length && _bit[i] & (0x80 >> (x & 7)) != 0 ? KatDurumu.yuksek : KatDurumu.belirsiz;
  }

  bool _bodrum(double e, double b) {
    // Harita kayarken her karede sorulur: uzaktaki noktada sınırlara bakılmaz.
    if (e < 36.85 || e > 37.35 || b < 27.1 || b > 27.9) return false;
    final y = _ilceler?.bul(e, b);
    return y?.ilce == 'Bodrum' && y?.il == 'Muğla';
  }
}
