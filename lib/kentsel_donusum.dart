/// Kentsel dönüşüm (kat karşılığı) hesabı.
class DonusumSonuc {
  const DonusumSonuc({
    required this.toplamInsaat,
    required this.malikPayi,
    required this.muteahhitPayi,
    required this.daireBasi,
    required this.daireBasiDeger,
  });
  final double toplamInsaat, malikPayi, muteahhitPayi, daireBasi;
  final double? daireBasiDeger;
}

/// Toplam inşaat alanı = arsa × emsal × (1 + emsal dışı %); malikler oranları kadar alır,
/// mevcut bağımsız bölüm sayısına eşit bölünür. Birim fiyat verilirse daire başı değer de hesaplanır.
DonusumSonuc donusumHesapla({
  required double arsa,
  required double emsal,
  required double emsalDisiYuzde,
  required double malikYuzde,
  required int daireSayisi,
  double? birimFiyat,
}) {
  final toplam = arsa * emsal * (1 + emsalDisiYuzde / 100);
  final malik = toplam * malikYuzde / 100;
  final basi = daireSayisi > 0 ? malik / daireSayisi : 0.0;
  return DonusumSonuc(
    toplamInsaat: toplam,
    malikPayi: malik,
    muteahhitPayi: toplam - malik,
    daireBasi: basi,
    daireBasiDeger: birimFiyat == null || birimFiyat <= 0 ? null : basi * birimFiyat,
  );
}
