import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Randevu r(int gun, int saat, {int sure = 60, bool yapildi = false, String tur = 'gosterim', String baslik = ''}) =>
      Randevu(
        tur: tur,
        baslik: baslik,
        baslangic: DateTime(2026, 12, gun, saat, 0),
        sureDk: sure,
        yapildi: yapildi,
      );

  test('toMap / fromMap gidiş dönüş', () {
    final a = Randevu(
      id: 7,
      tur: 'tapu',
      baslik: 'Tapu devri',
      baslangic: DateTime(2026, 12, 19, 10, 30),
      sureDk: 120,
      musteriId: 3,
      mulkId: 5,
      yer: 'Tapu Müdürlüğü',
      notlar: 'Kimlik ve vekalet',
      yapildi: true,
    );
    final b = Randevu.fromMap(a.toMap());
    expect(b.id, 7);
    expect(b.tur, 'tapu');
    expect(b.baslangic, DateTime(2026, 12, 19, 10, 30));
    expect(b.bitis, DateTime(2026, 12, 19, 12, 30));
    expect(b.musteriId, 3);
    expect(b.mulkId, 5);
    expect(b.yer, 'Tapu Müdürlüğü');
    expect(b.yapildi, isTrue);
  });

  test('başlık boşsa tür adı gösterilir; bilinmeyen tür "diğer" olur', () {
    expect(r(18, 10, tur: 'cekim').gorunenBaslik, 'Fotoğraf çekimi');
    expect(r(18, 10, baslik: '  Ali ile  ').gorunenBaslik, 'Ali ile');
    expect(RandevuTuru.bul('yok').kod, 'diger');
    expect(RandevuTuru.liste.map((t) => t.kod).toSet().length, RandevuTuru.liste.length);
  });

  test('gunIcin yalnızca o günü, saate göre sıralı döndürür', () {
    final liste = [r(18, 15), r(19, 9), r(18, 9), r(18, 12)];
    final bugun = Randevu.gunIcin(liste, DateTime(2026, 12, 18));
    expect(bugun.map((e) => e.baslangic.hour), [9, 12, 15]);
    expect(Randevu.gunIcin(liste, DateTime(2026, 12, 20)), isEmpty);
  });

  test('siradaki: biten ve tamamlananları atlar, sürmekte olanı verir', () {
    final liste = [
      r(18, 9),
      r(18, 12, yapildi: true),
      r(18, 14, sure: 90),
      r(18, 18),
      r(19, 8),
    ];
    // 14:30'da 14:00-15:30 randevusu sürüyor.
    expect(Randevu.siradaki(liste, DateTime(2026, 12, 18, 14, 30))!.baslangic.hour, 14);
    // 16:00'da sıradaki 18:00.
    expect(Randevu.siradaki(liste, DateTime(2026, 12, 18, 16, 0))!.baslangic.hour, 18);
    // Gün bittikten sonra ertesi gün.
    expect(Randevu.siradaki(liste, DateTime(2026, 12, 18, 20, 0))!.baslangic.day, 19);
    // Hepsi geçmişse null.
    expect(Randevu.siradaki(liste, DateTime(2026, 12, 25)), isNull);
  });
}
