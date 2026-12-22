import 'dart:convert';

/// Kiradaki bir mülkün sözleşmesi ve aylık ödemeleri. Ödenen aylar 'yyyy-aa' olarak tutulur.
class Kira {
  Kira({
    this.id,
    this.mulkId,
    this.musteriId,
    this.kiraciAd = '',
    this.kiraciTel = '',
    this.aylik = 0,
    this.odemeGunu = 1,
    this.depozito = 0,
    DateTime? baslangic,
    this.bitis,
    this.notlar = '',
    Set<String>? odenenler,
  }) : baslangic = baslangic ?? DateTime.now(),
       odenenler = odenenler ?? <String>{};

  int? id;
  int? mulkId, musteriId;
  String kiraciAd, kiraciTel;
  double aylik;
  int odemeGunu;
  double depozito;
  DateTime baslangic;
  DateTime? bitis;
  String notlar;
  Set<String> odenenler;

  static String ay(int yil, int ay) => '$yil-${ay.toString().padLeft(2, '0')}';
  static String ayOf(DateTime t) => ay(t.year, t.month);

  /// Ayın ödeme günü (ay kısaysa son gün).
  DateTime vade(int yil, int ay) {
    final son = DateTime(yil, ay + 1, 0).day;
    return DateTime(yil, ay, odemeGunu > son ? son : odemeGunu);
  }

  bool odendi(int yil, int ay) => odenenler.contains(Kira.ay(yil, ay));

  /// Sözleşme bu ayı kapsıyor mu?
  bool kapsar(int yil, int ay) {
    final a = DateTime(yil, ay);
    if (a.isBefore(DateTime(baslangic.year, baslangic.month))) return false;
    final b = bitis;
    return b == null || !a.isAfter(DateTime(b.year, b.month));
  }

  bool aktif(DateTime simdi) {
    final b = bitis;
    return b == null || !DateTime(simdi.year, simdi.month).isAfter(DateTime(b.year, b.month));
  }

  /// Bu ayın durumu: 'odendi', 'gecikti', 'bekliyor' ya da sözleşme dışındaysa 'yok'.
  /// [gun]: gecikmede kaç gün geçtiği, beklemede kaç gün kaldığı.
  ({String durum, int gun}) buAy(DateTime simdi) {
    if (!kapsar(simdi.year, simdi.month)) return (durum: 'yok', gun: 0);
    if (odendi(simdi.year, simdi.month)) return (durum: 'odendi', gun: 0);
    final v = vade(simdi.year, simdi.month);
    final bugun = DateTime(simdi.year, simdi.month, simdi.day);
    if (bugun.isAfter(v)) return (durum: 'gecikti', gun: bugun.difference(v).inDays);
    return (durum: 'bekliyor', gun: v.difference(bugun).inDays);
  }

  /// Vadesi geçmiş ama ödenmemiş aylar (eskiden yeniye).
  List<DateTime> gecikenAylar(DateTime simdi) {
    final out = <DateTime>[];
    final bugun = DateTime(simdi.year, simdi.month, simdi.day);
    var a = DateTime(baslangic.year, baslangic.month);
    while (!a.isAfter(DateTime(simdi.year, simdi.month))) {
      if (kapsar(a.year, a.month) && !odendi(a.year, a.month) && bugun.isAfter(vade(a.year, a.month))) {
        out.add(a);
      }
      a = DateTime(a.year, a.month + 1);
    }
    return out;
  }

  double gecikenTutar(DateTime simdi) => gecikenAylar(simdi).length * aylik;

  /// Bir sonraki yıllık artış tarihi (başlangıcın yıl dönümü).
  DateTime artisTarihi(DateTime simdi) {
    var y = simdi.year;
    var t = DateTime(y, baslangic.month, baslangic.day);
    if (!t.isAfter(DateTime(simdi.year, simdi.month, simdi.day))) t = DateTime(y + 1, baslangic.month, baslangic.day);
    return t;
  }

  /// Yasal üst sınıra göre en fazla yeni kira (oran yüzde olarak).
  double enFazlaYeniKira(double oran) => (aylik * (1 + oran / 100)).roundToDouble();

  Map<String, Object?> toMap() => {
    'id': id,
    'mulk_id': mulkId,
    'musteri_id': musteriId,
    'kiraci_ad': kiraciAd,
    'kiraci_tel': kiraciTel,
    'aylik': aylik,
    'odeme_gunu': odemeGunu,
    'depozito': depozito,
    'baslangic': baslangic.toIso8601String(),
    'bitis': bitis?.toIso8601String(),
    'notlar': notlar,
    'odenenler': jsonEncode((odenenler.toList()..sort())),
  };

  factory Kira.fromMap(Map<String, Object?> m) {
    Set<String> o = {};
    try {
      o = {for (final x in jsonDecode((m['odenenler'] as String?) ?? '[]') as List) '$x'};
    } catch (_) {}
    return Kira(
      id: m['id'] as int?,
      mulkId: m['mulk_id'] as int?,
      musteriId: m['musteri_id'] as int?,
      kiraciAd: (m['kiraci_ad'] as String?) ?? '',
      kiraciTel: (m['kiraci_tel'] as String?) ?? '',
      aylik: (m['aylik'] as num?)?.toDouble() ?? 0,
      odemeGunu: (m['odeme_gunu'] as int?) ?? 1,
      depozito: (m['depozito'] as num?)?.toDouble() ?? 0,
      baslangic: DateTime.tryParse('${m['baslangic']}') ?? DateTime.now(),
      bitis: DateTime.tryParse('${m['bitis']}'),
      notlar: (m['notlar'] as String?) ?? '',
      odenenler: o,
    );
  }
}
