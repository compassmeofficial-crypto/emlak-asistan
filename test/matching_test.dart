import 'package:emlak_asistan/matching.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Mulk mulk({double fiyat = 4000000, String durum = 'aktif'}) => Mulk(
        baslik: 'Test',
        islem: 'satilik',
        ilce: 'Çankaya',
        oda: 3,
        m2: 120,
        fiyat: fiyat,
        durum: durum,
      );

  Talep talep() => Talep(
        musteriId: 1,
        butceMax: 4200000,
        ilce: 'ÇANKAYA',
        odaMin: 3,
        m2Min: 100,
      );

  test('tüm kriterler uyunca skor 100 ve tam eşleşme', () {
    final r = Eslestirme.match(mulk(), talep());
    expect(r, isNotNull);
    expect(r!.score, 100);
    expect(r.exact, isTrue);
  });

  test('bütçeyi %10 içinde aşan mülk yakın eşleşme olur', () {
    final r = Eslestirme.match(mulk(fiyat: 4500000), talep());
    expect(r, isNotNull);
    expect(r!.exact, isFalse);
    expect(r.score, 80);
  });

  test('bütçeyi %10 üstünde aşan mülk eşleşmez', () {
    expect(Eslestirme.match(mulk(fiyat: 5000000), talep()), isNull);
  });

  test('işlem türü farklıysa eşleşmez', () {
    final t = talep()..islem = 'kiralik';
    expect(Eslestirme.match(mulk(), t), isNull);
  });

  test('aktif olmayan mülk eşleşmez', () {
    expect(Eslestirme.match(mulk(durum: 'satildi'), talep()), isNull);
  });

  test('Türkçe I/İ/ı farkı ilçe karşılaştırmasını bozmaz', () {
    expect(trNorm('KIRIKKALE'), trNorm('Kırıkkale'));
    expect(trNorm('İZMİR'), trNorm('izmir'));
  });

  test('kriter yoksa nötr skor verir', () {
    final t = Talep(musteriId: 1);
    final r = Eslestirme.match(mulk(), t);
    expect(r!.score, 50);
  });
}
