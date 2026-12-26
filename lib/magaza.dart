import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Uygulama iPhone'da mı çalışıyor (satın alma App Store'dan, metinlerde Google Play geçmez).
bool get kApple => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Paylaşım penceresinin çıkacağı yer. iOS 26'da iPhone da bunu ister, boş kalırsa paylaşım açılmaz.
Rect paylasimYeri() {
  final v = PlatformDispatcher.instance.views.firstOrNull;
  if (v == null || v.physicalSize.isEmpty) return const Rect.fromLTWH(0, 0, 1, 1);
  final b = v.physicalSize / v.devicePixelRatio;
  return Rect.fromLTWH(b.width / 2 - 1, b.height / 2 - 1, 2, 2);
}
