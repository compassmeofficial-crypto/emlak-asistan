import 'package:emlak_asistan/emsal_bank.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/valuation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18);

  Mulk subject({String ilce = 'Kadıköy', String mahalle = 'Caferağa', double m2 = 100}) =>
      Mulk(id: 1, baslik: 'Hedef', il: 'İstanbul', ilce: ilce, mahalle: mahalle, m2: m2);

  Mulk closed({
    int id = 10,
    String tur = 'daire',
    String il = 'İstanbul',
    String ilce = 'Kadıköy',
    String mahalle = 'Caferağa',
    double m2 = 100,
    double? kapanis = 5000000,
    double fiyat = 5200000,
    DateTime? tarih,
    DateTime? olusturma,
    double? enlem,
    double? boylam,
  }) =>
      Mulk(
        id: id,
        baslik: 'K$id',
        tur: tur,
        il: il,
        ilce: ilce,
        mahalle: mahalle,
        m2: m2,
        fiyat: fiyat,
        kapanisFiyat: kapanis,
        kapanisTarih: tarih,
        durum: 'satildi',
        enlem: enlem,
        boylam: boylam,
        olusturma: olusturma ?? DateTime.utc(2026, 10, 18),
      );

  List<int?> ids(List<BankComp> r) => r.map((e) => e.mulk.id).toList();

  group('mesafe', () {
    test('İstanbul-Ankara kuş uçuşu yaklaşık 349,4 km', () {
      expect(haversineKm(41.0082, 28.9784, 39.9334, 32.8597),
          closeTo(349.356, 0.01));
    });

    test('mesafe simetriktir', () {
      expect(haversineKm(41, 29, 40, 30),
          closeTo(haversineKm(40, 30, 41, 29), 1e-9));
      expect(haversineKm(41, 29, 40, 30), closeTo(139.689, 0.01));
    });

    test('ekvatorda 1 derece boylam yaklaşık 111,19 km', () {
      expect(haversineKm(0, 0, 0, 1), closeTo(111.1949, 0.001));
    });
  });

  group('koordinat metni', () {
    test('boşluk, noktalı virgül ve baştaki boşluklar kabul edilir', () {
      expect(parseLatLng('41.0 29.0'), isNotNull);
      expect(parseLatLng('41;29'), isNotNull);
      final r = parseLatLng(' 41.5 , 30.5 ');
      expect(r!.lat, 41.5);
      expect(r.lon, 30.5);
    });

    test('Türkiye sınır değerleri dahil, dışı reddedilir', () {
      expect(parseLatLng('35.0, 25.0'), isNotNull);
      expect(parseLatLng('43.0 45.0'), isNotNull);
      expect(parseLatLng('34.99, 30'), isNull);
      expect(parseLatLng('43.01 30'), isNull);
    });

    test('virgüllü ondalık, boş ve tek sayı reddedilir', () {
      expect(parseLatLng('41,0082; 28,9784'), isNull);
      expect(parseLatLng(''), isNull);
      expect(parseLatLng('41.0082'), isNull);
    });
  });

  group('seçim kuralları', () {
    test('alan sınırı: %35 fark dahil, %36 hariç (iki yönde)', () {
      expect(ids(EmsalBank.select(subject(), [closed(m2: 135)], now: now)), [10]);
      expect(EmsalBank.select(subject(), [closed(m2: 136)], now: now), isEmpty);
      expect(ids(EmsalBank.select(subject(), [closed(m2: 65)], now: now)), [10]);
      expect(EmsalBank.select(subject(), [closed(m2: 64)], now: now), isEmpty);
    });

    test('yaş sınırı: 365 gün dahil, 366 gün hariç', () {
      final d365 = now.subtract(const Duration(days: 365));
      final d366 = now.subtract(const Duration(days: 366));
      final a = EmsalBank.select(subject(), [closed(tarih: d365)], now: now);
      expect(a.single.comp.ageDays, 365);
      expect(EmsalBank.select(subject(), [closed(tarih: d366)], now: now), isEmpty);
    });

    test('eşit mesafe ve yaşta kapanış fiyatlı olan ilan fiyatlıdan önce gelir', () {
      final r = EmsalBank.select(
        subject(),
        [
          closed(id: 10, kapanis: null, fiyat: 4800000, tarih: DateTime.utc(2026, 10, 18)),
          closed(id: 11, tarih: DateTime.utc(2026, 10, 18)),
        ],
        now: now,
      );
      expect(ids(r), [11, 10]);
      expect(r[1].comp.price, 4800000);
    });

    test('kapanış fiyatı 0 ise ilan fiyatı kullanılır', () {
      final r = EmsalBank.select(
          subject(), [closed(kapanis: 0, tarih: DateTime.utc(2026, 10, 18))],
          now: now);
      expect(r.single.usedListingPrice, isTrue);
      expect(r.single.comp.price, 5200000);
    });

    test('hedefin m²\'si 0 ise alan filtresi uygulanmaz', () {
      final r = EmsalBank.select(
          subject(m2: 0), [closed(m2: 500, tarih: DateTime.utc(2026, 10, 18))],
          now: now);
      expect(ids(r), [10]);
    });

    test('farklı tür ve farklı il elenir', () {
      final pool = [
        closed(id: 10, tur: 'arsa', tarih: DateTime.utc(2026, 10, 18)),
        closed(id: 11, il: 'Ankara', tarih: DateTime.utc(2026, 10, 18)),
      ];
      expect(EmsalBank.select(subject(), pool, now: now), isEmpty);
    });

    test('hedefte mahalle yoksa 2 km, ilçe yoksa hiç eşleşme olmaz', () {
      final c = closed(tarih: DateTime.utc(2026, 10, 18));
      final a = EmsalBank.select(subject(mahalle: ''), [c], now: now);
      expect(a.single.comp.distanceKm, 2.0);
      expect(EmsalBank.select(subject(ilce: ''), [c], now: now), isEmpty);
    });

    test('büyük harf ve noktalı I farkı yer adı eşleşmesini bozmaz', () {
      final r = EmsalBank.select(
          subject(ilce: 'KADIKÖY', mahalle: 'CAFERAĞA'),
          [closed(tarih: DateTime.utc(2026, 10, 18))],
          now: now);
      expect(r.single.comp.distanceKm, 0.5);
    });

    test('kapanış tarihi yoksa oluşturma tarihi kullanılır', () {
      final r = EmsalBank.select(
          subject(),
          [closed(olusturma: now.subtract(const Duration(days: 100)))],
          now: now);
      expect(r.single.comp.ageDays, 100);
    });

    test('gelecek tarihli kayıt 0 gün sayılır', () {
      final r = EmsalBank.select(
          subject(),
          [closed(tarih: now.add(const Duration(days: 10)))],
          now: now);
      expect(r.single.comp.ageDays, 0);
    });

    test('boş havuz boş liste döner', () {
      expect(EmsalBank.select(subject(), const [], now: now), isEmpty);
    });

    test('koordinatla sıralama: yakın önce, 3 km üstü elenir', () {
      final s = subject()
        ..enlem = 41.0
        ..boylam = 29.0;
      final r = EmsalBank.select(
        s,
        [
          closed(id: 30, enlem: 41.02, boylam: 29.0, tarih: DateTime.utc(2026, 10, 18)),
          closed(id: 31, enlem: 41.01, boylam: 29.0, tarih: DateTime.utc(2026, 10, 18)),
          closed(id: 32, enlem: 41.03, boylam: 29.0, tarih: DateTime.utc(2026, 10, 18)),
        ],
        now: now,
      );
      expect(ids(r), [31, 30]);
      expect(r[0].comp.distanceKm, closeTo(1.112, 0.005));
      expect(r[1].comp.distanceKm, closeTo(2.224, 0.005));
    });

    test('mülk özellikleri emsale doğru aktarılır', () {
      final m = Mulk(
        id: 50,
        baslik: 'Özellikli',
        il: 'İstanbul',
        ilce: 'Kadıköy',
        mahalle: 'Caferağa',
        m2: 110,
        binaYasi: 12,
        kat: 3,
        toplamKat: 7,
        asansor: true,
        otopark: true,
        fiyat: 5200000,
        kapanisFiyat: 5000000,
        kapanisTarih: DateTime.utc(2026, 10, 18),
        durum: 'satildi',
      );
      final c = EmsalBank.select(subject(), [m], now: now).single.comp;
      expect(c.areaM2, 110);
      expect(c.buildingAge, 12);
      expect(c.floor, 3);
      expect(c.totalFloors, 7);
      expect(c.hasElevator, isTrue);
      expect(c.hasParking, isTrue);
    });

    test('banka emsalleri değerleme motoruna beslenir: orta 5 milyon, güven 69', () {
      final pool = [
        for (var i = 0; i < 3; i++)
          closed(id: 40 + i, tarih: DateTime.utc(2026, 10, 18)),
      ];
      final bank = EmsalBank.select(subject(), pool, now: now);
      final r = ValuationEngine.compute(
        const SubjectProperty(areaM2: 100),
        bank.map((b) => b.comp).toList(),
      );
      expect(r.ok, isTrue);
      expect(r.mid, closeTo(5000000, 1));
      expect(r.confidence, 69);
    });
  });

  group('CSV', () {
    test('boş metin ve yalnızca başlık hata verir', () {
      for (final t in ['', 'alan;fiyat']) {
        final r = EmsalCsv.parse(t);
        expect(r.comps, isEmpty);
        expect(r.errors.single, 'En az bir başlık ve bir veri satırı gerekli.');
      }
    });

    test('virgül ayraç ve noktalı ondalık', () {
      final r = EmsalCsv.parse('alan,fiyat,uzaklik\n100,5000000,1.5');
      expect(r.comps.single.price, 5000000);
      expect(r.comps.single.distanceKm, 1.5);
    });

    test('takma sütun adları: m², Bedel, Mesafe, Bina yaşı', () {
      final r = EmsalCsv.parse('m²;Bedel;Mesafe;Bina yaşı\n120;6.000.000;2;5');
      final c = r.comps.single;
      expect(c.areaM2, 120);
      expect(c.price, 6000000);
      expect(c.distanceKm, 2);
      expect(c.buildingAge, 5);
    });

    test('evet/hayır/var/yok/1/0/?/boş değerleri doğru çözülür', () {
      final r = EmsalCsv.parse('alan;fiyat;asansör;otopark\n'
          '100;1000000;Evet;1\n'
          '100;1000000;Hayır;0\n'
          '100;1000000;?;yok\n'
          '100;1000000;;var');
      expect(r.errors, isEmpty);
      expect(r.comps.map((c) => c.hasElevator), [true, false, null, null]);
      expect(r.comps.map((c) => c.hasParking), [true, false, false, true]);
    });

    test('CRLF, boş satır, TL ve ₺ simgeleri', () {
      final r = EmsalCsv.parse('alan;fiyat\r\n100;5.000.000 TL\r\n\r\n90;4.500.000₺\r\n');
      expect(r.comps.map((c) => c.price), [5000000, 4500000]);
    });

    test('eksik hücreli satır hata vermez, boş alanlar null kalır', () {
      final r = EmsalCsv.parse('alan;fiyat;kat\n100;5000000');
      expect(r.comps.single.floor, isNull);
      expect(r.errors, isEmpty);
    });

    test('negatif kat (bodrum) korunur', () {
      final r = EmsalCsv.parse('alan;fiyat;kat\n100;5000000;-1');
      expect(r.comps.single.floor, -1);
    });

    test('gün ondalıklıysa yuvarlanır (30,6 -> 31)', () {
      final r = EmsalCsv.parse('alan;fiyat;gün\n100;5000000;30,6');
      expect(r.comps.single.ageDays, 31);
    });

    test('tanınmayan sütunlar yok sayılır', () {
      final r = EmsalCsv.parse('alan;fiyat;renk\n100;5000000;mavi');
      expect(r.comps.length, 1);
      expect(r.errors, isEmpty);
    });

    test('fiyatı 0 olan satır hata olarak raporlanır', () {
      final r = EmsalCsv.parse('alan;fiyat\n100;0');
      expect(r.comps, isEmpty);
      expect(r.errors.single, 'Satır 2: alan veya fiyat okunamadı.');
    });
  });
}
