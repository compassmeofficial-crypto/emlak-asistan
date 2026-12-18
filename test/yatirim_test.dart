import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/yatirim.dart';
import 'package:flutter_test/flutter_test.dart';

YatirimGirdi girdi({
  double fiyat = 5000000,
  double kira = 25000,
  double gider = 2000,
  double masraf = 0,
  int yil = 3,
}) =>
    YatirimGirdi(
        alisFiyati: fiyat,
        aylikKira: kira,
        aylikGider: gider,
        alisMasrafiYuzde: masraf,
        yil: yil);

void main() {
  group('Yatirim.hesapla', () {
    test('baz örnek: %10 değer, %20 kira artışı, 3 yıl', () {
      final r = Yatirim.hesapla(
          girdi(), const Senaryo('Beklenen', degerArtisYuzde: 10, kiraArtisYuzde: 20));
      expect(r.ok, isTrue);
      expect(r.sonDeger, closeTo(6655000, 1));
      expect(r.toplamNetKira, closeTo(1020000, 1));
      expect(r.toplamKazanc, closeTo(2675000, 1));
      expect(r.toplamGetiriYuzde, closeTo(53.5, 0.01));
      expect(r.yillikBilesikYuzde!, closeTo(15.355, 0.01));
    });

    test('yıl yıl netler: 276.000, 336.000, 408.000', () {
      final r = Yatirim.hesapla(
          girdi(), const Senaryo('b', degerArtisYuzde: 10, kiraArtisYuzde: 20));
      expect(r.yillar.length, 3);
      expect(r.yillar[0].netKira, closeTo(276000, 1));
      expect(r.yillar[1].netKira, closeTo(336000, 1));
      expect(r.yillar[2].netKira, closeTo(408000, 1));
      expect(r.yillar[0].deger, closeTo(5500000, 1));
      expect(r.yillar[2].deger, closeTo(6655000, 1));
    });

    test('alım masrafı yatırılan tutarı büyütür', () {
      final r = Yatirim.hesapla(girdi(masraf: 2),
          const Senaryo('b', degerArtisYuzde: 10, kiraArtisYuzde: 20));
      expect(r.yatirilan, closeTo(5100000, 1));
      expect(r.toplamGetiriYuzde, closeTo(50.49, 0.01));
      expect(r.yillikBilesikYuzde!, closeTo(14.596, 0.01));
    });

    test('değer artışı 0, kira artışı 0: yalnız kira kazancı', () {
      final r = Yatirim.hesapla(
          girdi(), const Senaryo('t', degerArtisYuzde: 0, kiraArtisYuzde: 0));
      expect(r.sonDeger, closeTo(5000000, 1));
      expect(r.toplamKazanc, closeTo(828000, 1));
      expect(r.toplamGetiriYuzde, closeTo(16.56, 0.01));
    });

    test('değer düşüşü kayıp gösterir (negatif kazanç)', () {
      final r = Yatirim.hesapla(girdi(yil: 2),
          const Senaryo('k', degerArtisYuzde: -10, kiraArtisYuzde: 0));
      expect(r.sonDeger, closeTo(4050000, 1));
      expect(r.toplamKazanc, closeTo(-398000, 1));
      expect(r.toplamGetiriYuzde, lessThan(0));
    });

    test('geçersiz girdiler ok=false döner', () {
      const s = Senaryo('x', degerArtisYuzde: 5, kiraArtisYuzde: 5);
      expect(Yatirim.hesapla(girdi(fiyat: 0), s).ok, isFalse);
      expect(Yatirim.hesapla(girdi(yil: 0), s).ok, isFalse);
      expect(Yatirim.hesapla(girdi(kira: -1), s).ok, isFalse);
      expect(Yatirim.hesapla(girdi(yil: 31), s).ok, isFalse);
    });

    test('gider kiradan büyükse net kira negatif, yine hesaplanır', () {
      final r = Yatirim.hesapla(girdi(kira: 1000, gider: 3000),
          const Senaryo('x', degerArtisYuzde: 0, kiraArtisYuzde: 0));
      expect(r.ok, isTrue);
      expect(r.toplamNetKira, closeTo(-72000, 1));
    });
  });

  group('Yatirim.kiraGetirisi', () {
    test('brüt %6, net %5,52, geri dönüş 18,1 yıl', () {
      final k = Yatirim.kiraGetirisi(girdi());
      expect(k.brutYuzde, closeTo(6.0, 0.001));
      expect(k.netYuzde, closeTo(5.52, 0.001));
      expect(k.geriDonusYili!, closeTo(18.116, 0.001));
    });
    test('net gelir sıfırsa geri dönüş yok', () {
      expect(Yatirim.kiraGetirisi(girdi(kira: 2000)).geriDonusYili, isNull);
    });
  });

  group('FiyatKonumu', () {
    Mulk satilan(double m2, double kapanis, double lat) => Mulk(
          tur: 'daire', islem: 'satilik', durum: 'satildi', m2: m2,
          fiyat: kapanis, kapanisFiyat: kapanis,
          kapanisTarih: DateTime(2026, 10, 1), enlem: lat, boylam: 29.0,
        );
    final now = DateTime(2026, 12, 18);
    Mulk hedef(double fiyat) => Mulk(
        tur: 'daire', islem: 'satilik', m2: 100, fiyat: fiyat, enlem: 41.0, boylam: 29.0);

    // 50.000 TL/m² civarı 3 emsal
    final havuz = [satilan(100, 5000000, 41.001), satilan(100, 5000000, 41.002), satilan(100, 5000000, 41.003)];

    test('emsal ortancasının üstünde', () {
      final k = FiyatKonumu.hesapla(hedef(5600000), havuz, now: now);
      expect(k.yeterli, isTrue);
      expect(k.farkYuzde!, closeTo(12, 0.01));
      expect(k.metin, contains('%12'));
      expect(k.metin, contains('üstünde'));
    });
    test('emsal ortancasının altında', () {
      final k = FiyatKonumu.hesapla(hedef(4500000), havuz, now: now);
      expect(k.farkYuzde!, closeTo(-10, 0.01));
      expect(k.metin, contains('altında'));
    });
    test('±%3 içinde uyumlu', () {
      final k = FiyatKonumu.hesapla(hedef(5100000), havuz, now: now);
      expect(k.metin, contains('uyumlu'));
    });
    test('3 emsalden azsa karşılaştırma yapılmaz', () {
      final k = FiyatKonumu.hesapla(hedef(5600000), havuz.take(2).toList(), now: now);
      expect(k.yeterli, isFalse);
      expect(k.farkYuzde, isNull);
      expect(k.metin, contains('2'));
      expect(k.metin, contains('yeterli'));
    });
    test('fiyatı veya alanı olmayan mülkte karşılaştırma yapılmaz', () {
      expect(FiyatKonumu.hesapla(hedef(0), havuz, now: now).yeterli, isFalse);
      final m = Mulk(tur: 'daire', m2: 0, fiyat: 5000000, enlem: 41.0, boylam: 29.0);
      expect(FiyatKonumu.hesapla(m, havuz, now: now).yeterli, isFalse);
    });
  });

  group('Yasal uyarı', () {
    test('metin yatırım tavsiyesi ve ekspertiz olmadığını belirtir', () {
      expect(Yatirim.yasalUyari, contains('Yatırım danışmanlığı'));
      expect(Yatirim.yasalUyari, contains('ekspertiz'));
      expect(Yatirim.yasalUyari, contains('garanti'));
    });
  });
}
