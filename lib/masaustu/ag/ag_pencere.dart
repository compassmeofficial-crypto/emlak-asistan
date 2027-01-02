import 'package:flutter/services.dart';

import 'ag_motor.dart';

/// Windows penceresiyle konuşur: pencere kapatılınca program saatin yanındaki tepside çalışmaya
/// devam eder; bekleme moduna geçiş ve Windows'un kapanışı ofise bildirilir.
class AgPencere {
  static const _kanal = MethodChannel('compass/pencere');
  static bool _dinliyor = false;

  static Future<void> tepsiKur({required String ac, required String cikis, required String ipucu}) async {
    if (!_dinliyor) {
      _kanal.setMethodCallHandler(_gelen);
      _dinliyor = true;
    }
    try {
      await _kanal.invokeMethod<void>('tepsiKur', {'ac': ac, 'cikis': cikis, 'ipucu': ipucu});
    } catch (_) {
      // Eski pencere dosyasıyla derlenmişse sessizce geçilir.
    }
  }

  static Future<void> tepsiKaldir() async {
    try {
      await _kanal.invokeMethod<void>('tepsiKaldir');
    } catch (_) {}
  }

  /// Kurulum penceresi, açacağı programa öne geçme izni verir.
  static Future<void> klavyeyiVer() async {
    try {
      await _kanal.invokeMethod<void>('klavyeyiVer');
    } catch (_) {}
  }

  /// Açılan program önde mi, yazılanlar ona gidiyor mu?
  static Future<bool> programOnde() async {
    try {
      return await _kanal.invokeMethod<bool>('programOnde') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<dynamic> _gelen(MethodCall c) async {
    final m = AgMotor.ornek;
    switch (c.method) {
      case 'tepside':
        m.pencereDurumu('tepside');
      case 'acildi':
        m.pencereDurumu('cevrimici');
      case 'uyku':
        m.pencereDurumu('uyku');
      case 'uyandi':
        m.pencereDurumu('uyandi');
      case 'kapaniyor':
        m.pencereDurumu('kapandi');
      case 'cikis':
        m.pencereDurumu('cikti');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        try {
          await _kanal.invokeMethod<void>('kapat');
        } catch (_) {}
    }
    return null;
  }
}
