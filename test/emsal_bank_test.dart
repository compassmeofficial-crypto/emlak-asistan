import 'package:emlak_asistan/emsal_bank.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // UTC kullanılır: yaz/kış saati farkı gün sayısını kaydırmasın.
  final now = DateTime.utc(2026, 12, 18);

  Mulk subject() => Mulk(
        id: 1,
        baslik: 'Hedef',
        il: 'İstanbul',
        ilce: 'Kadıköy',
        mahalle: 'Caferağa',
        m2: 100,
      );

  Mulk closed({
    int id = 10,
    String ilce = 'Kadıköy',
    String mahalle = 'Caferağa',
    double m2 = 100,
    double? kapanis = 5000000,
    double fiyat = 5200000,
    DateTime? tarih,
    String durum = 'satildi',
    String islem = 'satilik',
    double? enlem,
    double? boylam,
  }) =>
      Mulk(
        id: id,
        baslik: 'K$id',
        il: 'İstanbul',
        ilce: ilce,
        mahalle: mahalle,
        m2: m2,
        fiyat: fiyat,
        kapanisFiyat: kapanis,
        kapanisTarih: tarih ?? DateTime.utc(2026, 10, 18),
        durum: durum,
        islem: islem,
        enlem: enlem,
        boylam: boylam,
        olusturma: tarih ?? DateTime.utc(2026, 10, 18),
      );

  test('0,01 derece enlem yaklaşık 1,112 km', () {
    expect(haversineKm(41.0, 29.0, 41.01, 29.0), closeTo(1.112, 0.005));
    expect(haversineKm(41.0, 29.0, 41.0, 29.0), 0);
  });

  test('koordinat metni çözülür, Türkiye dışı reddedilir', () {
    final r = parseLatLng('41.0082, 28.9784');
    expect(r, isNotNull);
    expect(r!.lat, 41.0082);
    expect(r.lon, 28.9784);
    expect(parseLatLng('51.5, -0.12'), isNull);
    expect(parseLatLng('abc'), isNull);
  });

  test('koordinatsız seçim: mahalle 0,5 km, ilçe 2 km; uygunsuzlar elenir', () {
    final pool = [
      closed(id: 10), // A: aynı mahalle, 61 gün
      closed(
          id: 11,
          mahalle: 'Fikirtepe',
          m2: 90,
          kapanis: null,
          fiyat: 4500000,
          tarih: DateTime.utc(2026, 6, 20)), // B: ilan fiyatı, 181 gün
      closed(id: 12, durum: 'aktif'), // C: kapanmamış
      closed(id: 13, m2: 160), // D: alan farkı %60
      closed(id: 14, ilce: 'Üsküdar', mahalle: 'Acıbadem'), // E: başka ilçe
      closed(id: 15, tarih: DateTime.utc(2025, 10, 1)), // F: 443 gün
      closed(id: 16, durum: 'kiralandi', islem: 'kiralik'), // G: kiralık
    ];
    final r = EmsalBank.select(subject(), pool, now: now);
    expect(r.map((e) => e.mulk.id), [10, 11]);

    expect(r[0].comp.distanceKm, 0.5);
    expect(r[0].comp.ageDays, 61);
    expect(r[0].comp.price, 5000000);
    expect(r[0].distanceEstimated, isTrue);
    expect(r[0].usedListingPrice, isFalse);

    expect(r[1].comp.distanceKm, 2.0);
    expect(r[1].comp.ageDays, 181);
    expect(r[1].comp.price, 4500000);
    expect(r[1].usedListingPrice, isTrue);
    expect(r[1].etiket, contains('ilan fiyatı'));
  });

  test('koordinat varsa gerçek mesafe kullanılır, 3 km üstü elenir', () {
    final s = subject()
      ..enlem = 41.0
      ..boylam = 29.0;
    final pool = [
      closed(id: 20, enlem: 41.01, boylam: 29.0, ilce: 'Başka'),
      closed(id: 21, enlem: 41.05, boylam: 29.0), // ~5,56 km
    ];
    final r = EmsalBank.select(s, pool, now: now);
    expect(r.length, 1);
    expect(r.first.mulk.id, 20);
    expect(r.first.comp.distanceKm, closeTo(1.112, 0.005));
    expect(r.first.distanceEstimated, isFalse);
  });

  test('hedef mülkün kendisi emsal olmaz', () {
    final self = closed(id: 1);
    expect(EmsalBank.select(subject(), [self], now: now), isEmpty);
  });

  test('en fazla 10 emsal döner, en yakınlar öncelikli', () {
    final pool = [
      for (var i = 0; i < 12; i++)
        closed(id: 100 + i, mahalle: i < 3 ? 'Caferağa' : 'Fikirtepe'),
    ];
    final r = EmsalBank.select(subject(), pool, now: now);
    expect(r.length, 10);
    expect(r.take(3).every((e) => e.comp.distanceKm == 0.5), isTrue);
  });

  test('kapanış alanları veritabanı haritasında korunur', () {
    final m = closed(id: 5);
    final back = Mulk.fromMap(m.toMap());
    expect(back.kapanisFiyat, 5000000);
    expect(back.kapanisTarih, DateTime.utc(2026, 10, 18));
    expect(back.kapandi, isTrue);
  });

  group('CSV', () {
    test('noktalı virgüllü Türkçe biçim', () {
      const text = 'Alan;Fiyat;Uzaklık;Gün;Bina yaşı;Kat;Toplam kat;Asansör;Otopark\n'
          '100;5.000.000;0,5;30;10;3;6;Var;Yok\n'
          '90;4.400.000;1;60;;;;;\n'
          'xx;1;;;;;;;';
      final r = EmsalCsv.parse(text);
      expect(r.comps.length, 2);
      expect(r.errors, ['Satır 4: alan veya fiyat okunamadı.']);

      final a = r.comps[0];
      expect(a.areaM2, 100);
      expect(a.price, 5000000);
      expect(a.distanceKm, 0.5);
      expect(a.ageDays, 30);
      expect(a.buildingAge, 10);
      expect(a.floor, 3);
      expect(a.totalFloors, 6);
      expect(a.hasElevator, isTrue);
      expect(a.hasParking, isFalse);

      final b = r.comps[1];
      expect(b.hasElevator, isNull);
      expect(b.buildingAge, isNull);
    });

    test('sekme ayraçlı Excel yapıştırması', () {
      final r = EmsalCsv.parse('alan\tfiyat\n100\t5000000');
      expect(r.comps.length, 1);
      expect(r.comps.first.price, 5000000);
    });

    test('zorunlu sütun yoksa hata verir', () {
      final r = EmsalCsv.parse('a;b\n1;2');
      expect(r.comps, isEmpty);
      expect(r.errors.single, contains('alan'));
    });
  });
}
