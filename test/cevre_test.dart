import 'package:emlak_asistan/cevre.dart';
import 'package:emlak_asistan/emsal_bank.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 37.03; // Bodrum civarı
const lon0 = 27.43;
final now = DateTime(2026, 12, 18);

// 0.0045 derece enlem ≈ 0,5 km; 0.018 ≈ 2 km; 0.036 ≈ 4 km.
Mulk arsa(
  double dLat, {
  double m2 = 500,
  double fiyat = 2500000,
  String durum = 'satildi',
  String tur = 'arsa',
  bool koordinat = true,
  DateTime? tarih,
  String islem = 'satilik',
}) =>
    Mulk(
      id: null,
      tur: tur,
      islem: islem,
      durum: durum,
      m2: m2,
      fiyat: fiyat,
      kapanisFiyat: durum == 'satildi' ? fiyat : null,
      kapanisTarih: tarih ?? DateTime(2026, 10, 1),
      enlem: koordinat ? lat0 + dLat : null,
      boylam: koordinat ? lon0 : null,
    );

CevreOzet analiz(List<Mulk> pool, {double m2 = 0, String tur = 'arsa'}) =>
    Cevre.analiz(lat: lat0, lon: lon0, tur: tur, islem: 'satilik', m2: m2, pool: pool, now: now);

void main() {
  group('medyan', () {
    test('boş liste null', () => expect(Cevre.medyan([]), isNull));
    test('tek sayı', () => expect(Cevre.medyan([7]), 7));
    test('tek adet: ortadaki', () => expect(Cevre.medyan([3, 1, 2]), 2));
    test('çift adet: ortadaki ikinin ortalaması', () => expect(Cevre.medyan([4, 1, 2, 3]), 2.5));
  });

  group('analiz', () {
    test('boş havuz: her şey boş, sayı uydurulmaz', () {
      final o = analiz([]);
      expect(o.emsaller, isEmpty);
      expect(o.aktifler, isEmpty);
      expect(o.medyanBirim, isNull);
      expect(o.minBirim, isNull);
      expect(o.maxBirim, isNull);
      expect(o.azVeri, isTrue);
    });

    test('yarıçap: 3 km içi alınır, 4 km hariç', () {
      final o = analiz([arsa(0.0045), arsa(0.018), arsa(0.036)]);
      expect(o.emsaller.length, 2);
      expect(o.emsaller.every((e) => e.comp.distanceKm <= EmsalBank.maxKm), isTrue);
    });

    test('yakın olan önce gelir', () {
      final o = analiz([arsa(0.018, fiyat: 3600000, m2: 600), arsa(0.0045)]);
      expect(o.emsaller.first.comp.distanceKm < o.emsaller.last.comp.distanceKm, isTrue);
    });

    test('farklı tür ve işlem ile koordinatsız kayıt elenir', () {
      final o = analiz([
        arsa(0.0045, tur: 'daire'),
        arsa(0.0045, islem: 'kiralik'),
        arsa(0.0045, koordinat: false),
        arsa(0.0045),
      ]);
      expect(o.emsaller.length, 1);
    });

    test('bir yıldan eski kapanış elenir', () {
      final o = analiz([arsa(0.0045, tarih: DateTime(2025, 12, 1)), arsa(0.0045)]);
      expect(o.emsaller.length, 1);
    });

    test('birim fiyat: medyan, en düşük, en yüksek (TL/m²)', () {
      // 5.000, 6.000, 6.000 TL/m²
      final o = analiz([
        arsa(0.0045, m2: 500, fiyat: 2500000),
        arsa(0.0045, m2: 600, fiyat: 3600000),
        arsa(0.009, m2: 700, fiyat: 4200000),
      ]);
      expect(o.medyanBirim, 6000);
      expect(o.minBirim, 5000);
      expect(o.maxBirim, 6000);
    });

    test('iki emsalde medyan ortalama alır', () {
      final o = analiz([
        arsa(0.0045, m2: 500, fiyat: 2500000), // 5000
        arsa(0.009, m2: 600, fiyat: 3600000), // 6000
      ]);
      expect(o.medyanBirim, 5500);
    });

    test('az veri: 3 emsalin altı uyarı', () {
      expect(analiz([arsa(0.0045), arsa(0.009)]).azVeri, isTrue);
      expect(analiz([arsa(0.0045), arsa(0.009), arsa(0.0135)]).azVeri, isFalse);
    });

    test('alan girilirse ±%35 dışı emsal elenir', () {
      final pool = [arsa(0.0045, m2: 500), arsa(0.0045, m2: 2000, fiyat: 10000000)];
      expect(analiz(pool).emsaller.length, 2);
      expect(analiz(pool, m2: 520).emsaller.length, 1);
    });

    test('aktif ilanlar: yakın olan ve koordinatlı olanlar, mesafeye göre', () {
      final o = analiz([
        arsa(0.018, durum: 'aktif'),
        arsa(0.009, durum: 'aktif'),
        arsa(0.036, durum: 'aktif'),
        arsa(0.009, durum: 'aktif', koordinat: false),
        arsa(0.0045), // kapanmış: aktif listesine girmez
      ]);
      expect(o.aktifler.length, 2);
      expect(o.aktifler.first.km < o.aktifler.last.km, isTrue);
      expect(o.aktifler.first.km, closeTo(1.0, 0.05));
    });

    test('aktif ilan birim fiyat hesabına katılmaz', () {
      final o = analiz([arsa(0.0045, durum: 'aktif', m2: 100, fiyat: 99000000)]);
      expect(o.medyanBirim, isNull);
    });
  });
}
