import 'package:emlak_asistan/matching.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Mulk mulk({
    double fiyat = 4000000,
    String ilce = 'Çankaya',
    int oda = 3,
    double m2 = 120,
    String islem = 'satilik',
  }) =>
      Mulk(
        baslik: 'Test',
        islem: islem,
        ilce: ilce,
        oda: oda,
        m2: m2,
        fiyat: fiyat,
      );

  Talep tam() => Talep(
        musteriId: 1,
        butceMax: 4200000,
        ilce: 'Çankaya',
        odaMin: 3,
        m2Min: 100,
      );

  test('bütçeyi tam %10 aşan mülk sınırda yakın eşleşme olur (skor 80)', () {
    final r = Eslestirme.match(mulk(fiyat: 4620000), tam());
    expect(r, isNotNull);
    expect(r!.exact, isFalse);
    expect(r.score, 80);
  });

  test('sınırın 1 TL üstü eşleşmez', () {
    expect(Eslestirme.match(mulk(fiyat: 4620001), tam()), isNull);
  });

  test('bütçe alt sınırının altındaki mülk eşleşmez', () {
    final t = tam()..butceMin = 2000000;
    expect(Eslestirme.match(mulk(fiyat: 1900000), t), isNull);
  });

  test('alt sınır ile üst sınır arasındaki mülk tam eşleşir', () {
    final t = tam()..butceMin = 2000000;
    final r = Eslestirme.match(mulk(fiyat: 2500000), t);
    expect(r!.score, 100);
    expect(r.exact, isTrue);
  });

  test('farklı ilçe eşleşmez', () {
    expect(Eslestirme.match(mulk(ilce: 'Keçiören'), tam()), isNull);
  });

  test('yetersiz oda eşleşmez', () {
    expect(Eslestirme.match(mulk(oda: 2), tam()), isNull);
  });

  test('yetersiz metrekare eşleşmez, tam sınır eşleşir', () {
    expect(Eslestirme.match(mulk(m2: 99), tam()), isNull);
    expect(Eslestirme.match(mulk(m2: 100), tam()), isNotNull);
  });

  test('yalnızca bütçe kriteri: içinde 100, yakın aşımda 50', () {
    final t = Talep(musteriId: 1, butceMax: 4200000);
    expect(Eslestirme.match(mulk(), t)!.score, 100);
    final yakin = Eslestirme.match(mulk(fiyat: 4400000), t)!;
    expect(yakin.score, 50);
    expect(yakin.exact, isFalse);
  });

  test('bütçe + ilçe, yakın aşım: (20+25)/65 = 69', () {
    final t = Talep(musteriId: 1, butceMax: 4200000, ilce: 'Çankaya');
    expect(Eslestirme.match(mulk(fiyat: 4400000), t)!.score, 69);
  });

  test('bütçe + ilçe + oda, yakın aşım: (20+25+20)/85 = 76', () {
    final t =
        Talep(musteriId: 1, butceMax: 4200000, ilce: 'Çankaya', odaMin: 3);
    expect(Eslestirme.match(mulk(fiyat: 4400000), t)!.score, 76);
  });

  test('kiralık talep kiralık mülkle eşleşir', () {
    final t = Talep(musteriId: 1, islem: 'kiralik', butceMax: 30000);
    final r = Eslestirme.match(mulk(islem: 'kiralik', fiyat: 25000), t);
    expect(r!.score, 100);
  });

  test('bütçesiz talepte ilçe ve oda uyarsa skor 100', () {
    final t = Talep(musteriId: 1, ilce: 'Çankaya', odaMin: 3);
    expect(Eslestirme.match(mulk(), t)!.score, 100);
  });

  test('ilçe karşılaştırması büyük/küçük harf ve noktalı I farkını yok sayar', () {
    final t = Talep(musteriId: 1, ilce: 'KADIKÖY');
    expect(Eslestirme.match(mulk(ilce: 'Kadıköy'), t), isNotNull);
  });
}
