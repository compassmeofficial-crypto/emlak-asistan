import 'dart:convert';

/// Program Pro'yu eşleşen telefondan alır: telefon Pro ise bu bilgisayar da Pro olur
/// (1 Pro telefon = 1 bilgisayar). Telefon 7 gün görünmezse ya da Pro'dan çıkarsa ücretsiz plana döner.
class ProKaynak {
  static const gecerlilik = Duration(days: 7);

  static Map<String, dynamic> _telefonlar(Map<String, String> ayar) {
    try {
      final j = jsonDecode(ayar['pro_tel'] ?? '{}');
      return j is Map ? Map<String, dynamic>.from(j) : {};
    } catch (_) {
      return {};
    }
  }

  static bool _taze(String? iso, DateTime simdi) {
    final t = DateTime.tryParse(iso ?? '');
    return t != null && simdi.difference(t) < gecerlilik && !t.isAfter(simdi.add(const Duration(days: 1)));
  }

  /// Eşleşen telefonlardan biri son 7 günde "Pro'yum" dediyse.
  static bool telefondan(Map<String, String> ayar, DateTime simdi) => _telefonlar(ayar).values.any(
        (v) => v is Map && v['p'] == 1 && _taze(v['t'] as String?, simdi),
      );

  /// Telefonun bildirdiği Pro durumu ayara yazılacak hâle getirilir; değişiklik yoksa null.
  /// Aynı durum 12 saatte bir yenilenir (her eşitlemede yazmamak için).
  static String? telefonBildirdi(Map<String, String> ayar, String cihaz, bool pro, DateTime simdi) {
    final m = _telefonlar(ayar);
    final eski = m[cihaz];
    if (eski is Map && eski['p'] == (pro ? 1 : 0)) {
      final t = DateTime.tryParse(eski['t'] as String? ?? '');
      if (t != null && simdi.difference(t) < const Duration(hours: 12)) return null;
    }
    m[cihaz] = {'p': pro ? 1 : 0, 't': simdi.toIso8601String()};
    return jsonEncode(m);
  }
}
