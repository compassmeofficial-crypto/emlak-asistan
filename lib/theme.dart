import 'package:flutter/material.dart';

/// Tasarım dili: beyaz zemin, lacivert ana renk, seyrek kırmızı vurgu.
/// Koyu tema yoktur. Fiyat ve başlıklarda serif yazı, geri kalanda sans.
class Renk {
  static const lacivert = Color(0xFF0B1F3A);
  static const lacivertOrta = Color(0xFF1D3B6E);
  static const lacivertAcik = Color(0xFFE8EEF7);
  static const kirmizi = Color(0xFFC8102E);
  static const kirmiziAcik = Color(0xFFFCE9EC);
  static const zemin = Color(0xFFF6F8FB);
  static const yuzey = Colors.white;
  static const cizgi = Color(0xFFE2E8F0);
  static const soluk = Color(0xFF5B6B82);
  static const notrAcik = Color(0xFFEEF1F5);
}

class Yazi {
  static const sans = 'DejaVu';
  static const serif = 'DejaVuSerif';

  /// Büyük fiyat ve rakamlar.
  static const fiyat = TextStyle(
      fontFamily: serif,
      fontWeight: FontWeight.w700,
      color: Renk.lacivert,
      height: 1.15);

  static const baslik = TextStyle(
      fontFamily: serif,
      fontWeight: FontWeight.w700,
      color: Renk.lacivert,
      fontSize: 22,
      height: 1.2);
}

ThemeData tasarimTemasi() {
  const scheme = ColorScheme.light(
    primary: Renk.lacivert,
    onPrimary: Colors.white,
    primaryContainer: Renk.lacivertAcik,
    onPrimaryContainer: Renk.lacivert,
    secondary: Renk.kirmizi,
    onSecondary: Colors.white,
    secondaryContainer: Renk.kirmiziAcik,
    onSecondaryContainer: Renk.kirmizi,
    error: Renk.kirmizi,
    onError: Colors.white,
    errorContainer: Renk.kirmiziAcik,
    onErrorContainer: Renk.kirmizi,
    surface: Renk.yuzey,
    onSurface: Renk.lacivert,
    onSurfaceVariant: Renk.soluk,
    outline: Renk.cizgi,
    outlineVariant: Renk.cizgi,
    surfaceTint: Colors.transparent,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: Yazi.sans,
    scaffoldBackgroundColor: Renk.zemin,
    dividerColor: Renk.cizgi,
    appBarTheme: const AppBarTheme(
      backgroundColor: Renk.zemin,
      foregroundColor: Renk.lacivert,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontFamily: Yazi.serif,
          fontWeight: FontWeight.w700,
          fontSize: 22,
          color: Renk.lacivert),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Renk.lacivert,
      unselectedLabelColor: Renk.soluk,
      indicatorColor: Color(0xFFE9B94E),
      labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Renk.yuzey,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: Colors.transparent,
      labelPadding: EdgeInsets.zero,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: Yazi.sans,
            fontSize: 11,
            fontWeight:
                s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? Renk.lacivert : Renk.soluk,
          )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Renk.lacivert,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: Yazi.sans, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Renk.lacivert,
        side: const BorderSide(color: Renk.cizgi),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: Yazi.sans, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Renk.kirmizi,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Renk.yuzey,
      selectedColor: Renk.lacivert,
      labelStyle: const TextStyle(
          fontFamily: Yazi.sans, color: Renk.lacivert, fontWeight: FontWeight.w600),
      secondaryLabelStyle:
          const TextStyle(
              fontFamily: Yazi.sans, color: Colors.white, fontWeight: FontWeight.w600),
      checkmarkColor: Colors.white,
      side: const BorderSide(color: Renk.cizgi),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Renk.yuzey,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Renk.cizgi)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Renk.cizgi)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Renk.lacivert, width: 1.6)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: Renk.lacivert,
        selectedForegroundColor: Colors.white,
        foregroundColor: Renk.lacivert,
        side: const BorderSide(color: Renk.cizgi),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Renk.lacivert,
      contentTextStyle: TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
