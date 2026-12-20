import 'l10n.dart';
import 'models.dart';

/// Türkçe büyük/küçük harf farklarını yok sayan karşılaştırma anahtarı.
String trNorm(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase()
    .trim();

/// Büyük/küçük harf ve noktalı/noktasız I farkını yok sayan "içerir" kontrolü.
/// Dart'ın toLowerCase'i 'İ' harfini bozduğu için aramada bu kullanılır.
/// Türkçe harfler sadeleştirilir: "cankaya" yazan "Çankaya"yı bulur.
bool trContains(String haystack, String needle) =>
    _fold(haystack).contains(_fold(needle));

/// Aramada İngilizce klavyeyle yazılanı da bulmak için Türkçe harfler sadeleştirilir.
/// Aramada kullanılan sadeleştirilmiş anahtar ("cankaya" = "Çankaya").
String trFold(String s) => _fold(s);

String _fold(String s) => trNorm(s)
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ö', 'o')
    .replaceAll('ş', 's')
    .replaceAll('ü', 'u');

class MatchResult {
  const MatchResult({
    required this.talep,
    required this.mulk,
    required this.score,
    required this.exact,
    required this.reasons,
  });

  final Talep talep;
  final Mulk mulk;

  /// 0-100.
  final int score;

  /// false: bütçeyi en çok %10 aşan "yakın" eşleşme.
  final bool exact;
  final List<String> reasons;
}

class Eslestirme {
  static const double nearBudgetTolerance = 0.10;

  /// Mülk talebi karşılamıyorsa null döner.
  static MatchResult? match(Mulk m, Talep t) {
    if (m.durum != 'aktif') return null;
    if (t.islem != m.islem) return null;

    final reasons = <String>[];
    var score = 0.0;
    var maxScore = 0.0;
    var exact = true;

    final hasMax = t.butceMax != null && t.butceMax! > 0;
    final hasMin = t.butceMin != null && t.butceMin! > 0;
    if (hasMax || hasMin) {
      maxScore += 40;
      if (hasMin && m.fiyat < t.butceMin!) return null;
      if (hasMax && m.fiyat > t.butceMax!) {
        if (m.fiyat <= t.butceMax! * (1 + nearBudgetTolerance)) {
          exact = false;
          score += 20;
          reasons.add(L.t('matching.butceyi_en_cok_10_asiyor'));
        } else {
          return null;
        }
      } else {
        score += 40;
        reasons.add(L.t('matching.butceye_uyuyor'));
      }
    }

    if (t.ilce.trim().isNotEmpty) {
      maxScore += 25;
      if (trNorm(t.ilce) != trNorm(m.ilce)) return null;
      score += 25;
      reasons.add(L.t('matching.ilce_ayni', {'ilce': m.ilce}));
    }

    if (t.odaMin > 0) {
      maxScore += 20;
      if (m.oda < t.odaMin) return null;
      score += 20;
      reasons.add(L.t('matching.oda_sayisi_yeterli'));
    }

    if (t.m2Min > 0) {
      maxScore += 15;
      if (m.m2 < t.m2Min) return null;
      score += 15;
      reasons.add(L.t('matching.metrekare_yeterli'));
    }

    if (maxScore == 0) {
      return MatchResult(
        talep: t,
        mulk: m,
        score: 50,
        exact: true,
        reasons: [L.t('matching.talepte_kriter_belirtilmemis')],
      );
    }
    return MatchResult(
      talep: t,
      mulk: m,
      score: (100 * score / maxScore).round(),
      exact: exact,
      reasons: reasons,
    );
  }
}
