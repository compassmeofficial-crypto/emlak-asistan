import 'package:flutter/material.dart';

/// Tasarım dili: aydınlık temada beyaz zemin, lacivert ana renk, seyrek kırmızı vurgu; karanlık
/// temada koyu lacivert-gri zemin. Renkler `koyu` bayrağına göre değişir (uygulama kökünde ayarlanır).
/// Fiyat ve başlıklarda serif yazı, geri kalanda sans.
class Renk {
  /// Karanlık tema etkin mi? MaterialApp oluşturulurken [TemaModu] tarafından ayarlanır.
  static bool koyu = false;

  /// Ana sekmelerin zemininde desenli bir görsel var mı? Varsa soluk yazı güçlenir ki desenin üstünde okunsun.
  static bool desenli = false;

  static Color _s(int acik, int karanlik) => Color(koyu ? karanlik : acik);

  /// Metin, simge ve çizgi olarak kullanılan ana renk (karanlıkta açık renk).
  static Color get lacivert => _s(0xFF0B1F3A, 0xFFE8EEF7);

  /// Marka dolgusu: üstüne beyaz yazı gelen düğme, kart ve seçili öğe zeminleri.
  static Color get lacivertDolgu => _s(0xFF0B1F3A, 0xFF2D5599);
  static Color get lacivertOrta => _s(0xFF1D3B6E, 0xFF3A66B5);
  static Color get lacivertAcik => _s(0xFFE8EEF7, 0xFF1B2A44);
  /// Altın yazı; açık zeminde okunsun diye açık temada koyulaşır.
  static Color get altinYazi => _s(0xFF7A5A12, 0xFFE9B94E);
  static Color get kirmizi => _s(0xFFC8102E, 0xFFE5384F);
  static Color get kirmiziAcik => _s(0xFFFCE9EC, 0xFF3A1A22);
  static Color get zemin => _s(0xFFF6F8FB, 0xFF0B1220);
  static Color get yuzey => _s(0xFFFFFFFF, 0xFF152033);
  static Color get cizgi => _s(0xFFE2E8F0, 0xFF2A3850);
  static Color get soluk => desenli ? _s(0xFF3E4C62, 0xFFC3CEDE) : _s(0xFF5B6B82, 0xFF9DABC0);
  static Color get notrAcik => _s(0xFFEEF1F5, 0xFF1C283B);

  /// Üzerinde beyaz yazı olan kırmızı dolgu (düğme, FAB).
  static Color get kirmiziDolgu => _s(0xFFC8102E, 0xFFD62F46);
}

class Yazi {
  static const sans = 'DejaVu';
  static const serif = 'DejaVuSerif';

  /// Büyük fiyat ve rakamlar.
  static TextStyle get fiyat => TextStyle(
      fontFamily: serif,
      fontWeight: FontWeight.w700,
      color: Renk.lacivert,
      height: 1.15);

  static TextStyle get baslik => TextStyle(
      fontFamily: serif,
      fontWeight: FontWeight.w700,
      color: Renk.lacivert,
      fontSize: 22,
      height: 1.2);
}

/// [koyu] true ise karanlık tema üretir. Renk getter'ları [Renk.koyu] bayrağına baktığı için
/// bayrak üretim süresince ayarlanır ve sonra eski değerine döndürülür.
ThemeData tasarimTemasi({bool koyu = false}) {
  final onceki = Renk.koyu;
  Renk.koyu = koyu;
  try {
    return _tema(koyu);
  } finally {
    Renk.koyu = onceki;
  }
}

ThemeData _tema(bool koyu) {
  final scheme = ColorScheme(
    brightness: koyu ? Brightness.dark : Brightness.light,
    primary: koyu ? const Color(0xFF8FB0E8) : Renk.lacivert,
    onPrimary: koyu ? const Color(0xFF0B1F3A) : Colors.white,
    primaryContainer: Renk.lacivertAcik,
    onPrimaryContainer: Renk.lacivert,
    secondary: Renk.kirmizi,
    onSecondary: Colors.white,
    secondaryContainer: Renk.kirmiziAcik,
    onSecondaryContainer: koyu ? const Color(0xFFFF8A9A) : Renk.kirmizi,
    error: Renk.kirmizi,
    onError: Colors.white,
    errorContainer: Renk.kirmiziAcik,
    onErrorContainer: koyu ? const Color(0xFFFF8A9A) : Renk.kirmizi,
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
    canvasColor: Renk.yuzey,
    cardColor: Renk.yuzey,
    dialogTheme: DialogThemeData(backgroundColor: Renk.yuzey, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: Renk.yuzey, surfaceTintColor: Colors.transparent),
    popupMenuTheme: PopupMenuThemeData(color: Renk.yuzey, surfaceTintColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected) ? Colors.white : (koyu ? const Color(0xFF9DABC0) : null)),
      trackColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected) ? Renk.lacivertDolgu : (koyu ? const Color(0xFF2A3850) : null)),
    ),
    dividerColor: Renk.cizgi,
    appBarTheme: AppBarTheme(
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
    // Üst menüler: seçili sekmenin arkasında logo renginde parlayan altın hap.
    tabBarTheme: TabBarThemeData(
      labelColor: const Color(0xFF0B1F3A),
      unselectedLabelColor: Renk.soluk,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      splashFactory: InkSparkle.splashFactory,
      overlayColor: WidgetStatePropertyAll(const Color(0xFFE9B94E).withValues(alpha: 0.10)),
      indicator: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE9A8), Color(0xFFE9B94E), Color(0xFFD39B2E)],
        ),
        boxShadow: [BoxShadow(color: const Color(0xFFE9B94E).withValues(alpha: 0.45), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
    ),
    // Sayfa geçişleri: yumuşak belirme ve hafif yukarı kayma.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: AltinSayfaGecisi(),
      TargetPlatform.iOS: AltinSayfaGecisi(),
    }),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Color(0xFFE9B94E)),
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
        backgroundColor: Renk.lacivertDolgu,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: Yazi.sans, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Renk.lacivert,
        side: BorderSide(color: Renk.cizgi),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: Yazi.sans, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: const Color(0xFFE9B94E),
      foregroundColor: const Color(0xFF0B1F3A),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Renk.yuzey,
      selectedColor: Renk.lacivertDolgu,
      labelStyle: TextStyle(
          fontFamily: Yazi.sans, color: Renk.lacivert, fontWeight: FontWeight.w600),
      secondaryLabelStyle:
          const TextStyle(
              fontFamily: Yazi.sans, color: Colors.white, fontWeight: FontWeight.w600),
      checkmarkColor: Colors.white,
      side: BorderSide(color: Renk.cizgi),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Renk.yuzey,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Renk.cizgi)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Renk.cizgi)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Renk.lacivert, width: 1.6)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: Renk.lacivertDolgu,
        selectedForegroundColor: Colors.white,
        foregroundColor: Renk.lacivert,
        side: BorderSide(color: Renk.cizgi),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: koyu ? const Color(0xFF2A3850) : Renk.lacivertDolgu,
      contentTextStyle: TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0x99E9B94E)),
      ),
    ),
  );
}

/// Sayfa açılışı: yeni sayfa hafifçe aşağıdan belirir, alttaki sayfa biraz kararır.
class AltinSayfaGecisi extends PageTransitionsBuilder {
  const AltinSayfaGecisi();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final giris = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: giris,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(giris),
        child: FadeTransition(
          opacity: Tween(begin: 1.0, end: 0.85).animate(secondaryAnimation),
          child: child,
        ),
      ),
    );
  }
}
