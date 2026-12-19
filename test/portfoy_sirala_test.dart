import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<Mulk> ornek() => [
        Mulk(id: 1, baslik: 'Çiçek Sokak', fiyat: 3000000, m2: 100,
            olusturma: DateTime(2026, 1, 10), yetkiBitis: DateTime(2027, 3, 1)),
        Mulk(id: 2, baslik: 'Ada Apt', fiyat: 1000000, m2: 250,
            olusturma: DateTime(2026, 3, 5)),
        Mulk(id: 3, baslik: 'Bahçe Evi', fiyat: 2000000, m2: 60,
            olusturma: DateTime(2026, 2, 1), yetkiBitis: DateTime(2026, 12, 25)),
      ];

  List<int> idler(String kod) {
    final l = ornek();
    mulkleriSirala(l, kod);
    return [for (final m in l) m.id!];
  }

  test('önce en yeni / önce en eski', () {
    expect(idler('yeni'), [2, 3, 1]);
    expect(idler('eski'), [1, 3, 2]);
  });

  test('fiyata göre', () {
    expect(idler('fiyat_art'), [2, 3, 1]);
    expect(idler('fiyat_azal'), [1, 3, 2]);
  });

  test('büyüklüğe göre büyükten küçüğe', () {
    expect(idler('m2_azal'), [2, 1, 3]);
  });

  test('yetkisi önce bitecek olan başta, yetkisi olmayan sonda', () {
    expect(idler('yetki'), [3, 1, 2]);
  });

  test('ada göre A-Z Türkçe harflerle', () {
    expect(idler('ad'), [2, 3, 1]);
  });

  test('bilinmeyen kod en yeniye düşer; her seçenek tanımlı', () {
    expect(idler('bilinmiyor'), [2, 3, 1]);
    for (final k in portfoySiralari.keys) {
      expect(idler(k).length, 3, reason: k);
    }
  });

  test('eşit değerlerde numaraya göre sabit sıra', () {
    final l = [
      Mulk(id: 5, baslik: 'a', fiyat: 100, olusturma: DateTime(2026, 1, 1)),
      Mulk(id: 4, baslik: 'b', fiyat: 100, olusturma: DateTime(2026, 1, 1)),
    ];
    mulkleriSirala(l, 'fiyat_art');
    expect([for (final m in l) m.id], [4, 5]);
    mulkleriSirala(l, 'yeni');
    expect([for (final m in l) m.id], [5, 4]);
  });
}
