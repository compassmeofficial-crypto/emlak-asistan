import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/matching.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mulk', () {
    Mulk dolu() => Mulk(
          id: 7,
          baslik: 'Deniz manzaralı 3+1',
          tur: 'daire',
          islem: 'satilik',
          il: 'İstanbul',
          ilce: 'Kadıköy',
          mahalle: 'Caferağa',
          ada: '12',
          parsel: '34',
          enlem: 41.0082,
          boylam: 28.9784,
          m2: 125.5,
          oda: 3,
          kat: 4,
          toplamKat: 8,
          binaYasi: 12,
          asansor: true,
          otopark: false,
          fiyat: 6250000,
          durum: 'satildi',
          yetkiBitis: DateTime.utc(2027, 3, 1),
          sahipMusteriId: 9,
          notlar: 'Not',
          kapanisFiyat: 6000000,
          kapanisTarih: DateTime.utc(2026, 11, 20),
          olusturma: DateTime.utc(2026, 1, 5),
        );

    test('toMap/fromMap hiçbir alanı kaybetmez', () {
      final a = dolu();
      final b = Mulk.fromMap(a.toMap());
      expect(b.id, 7);
      expect(b.baslik, a.baslik);
      expect(b.il, 'İstanbul');
      expect(b.ilce, 'Kadıköy');
      expect(b.mahalle, 'Caferağa');
      expect(b.ada, '12');
      expect(b.parsel, '34');
      expect(b.enlem, 41.0082);
      expect(b.boylam, 28.9784);
      expect(b.m2, 125.5);
      expect(b.oda, 3);
      expect(b.kat, 4);
      expect(b.toplamKat, 8);
      expect(b.binaYasi, 12);
      expect(b.asansor, isTrue);
      expect(b.otopark, isFalse);
      expect(b.fiyat, 6250000);
      expect(b.durum, 'satildi');
      expect(b.yetkiBitis, DateTime.utc(2027, 3, 1));
      expect(b.sahipMusteriId, 9);
      expect(b.notlar, 'Not');
      expect(b.kapanisFiyat, 6000000);
      expect(b.kapanisTarih, DateTime.utc(2026, 11, 20));
      expect(b.olusturma, DateTime.utc(2026, 1, 5));
    });

    test('mantıksal alanlar veritabanında 1/0 olarak saklanır', () {
      final m = dolu().toMap();
      expect(m['asansor'], 1);
      expect(m['otopark'], 0);
    });

    test('boş harita varsayılan değerlerle okunur', () {
      final m = Mulk.fromMap({});
      expect(m.tur, 'daire');
      expect(m.islem, 'satilik');
      expect(m.durum, 'aktif');
      expect(m.fiyat, 0);
      expect(m.kapanisFiyat, isNull);
      expect(m.kapandi, isFalse);
    });

    test('kapandi: satıldı ve kiralandı true, aktif ve pasif false', () {
      for (final d in ['satildi', 'kiralandi']) {
        expect(Mulk(durum: d).kapandi, isTrue);
      }
      for (final d in ['aktif', 'pasif']) {
        expect(Mulk(durum: d).kapandi, isFalse);
      }
    });

    test('kopya üzerindeki değişiklik aslı etkilemez (form güvenliği)', () {
      final asil = Mulk(id: 1, baslik: 'A', durum: 'aktif');
      final kopya = Mulk.fromMap(asil.toMap())..durum = 'satildi';
      expect(asil.durum, 'aktif');
      expect(kopya.durum, 'satildi');
    });

    test('konum yalnızca dolu parçaları virgülle birleştirir', () {
      expect(Mulk(ilce: 'Kadıköy', il: 'İstanbul').konum, 'Kadıköy, İstanbul');
      expect(Mulk().konum, '');
    });
  });

  group('diğer modeller', () {
    test('Musteri gidiş-dönüş', () {
      final a = Musteri(
          id: 2,
          ad: 'Ayşe',
          telefon: '0555 123 45 67',
          tur: 'kiraci',
          asama: 'pazarlik',
          kaynak: 'tavsiye',
          notlar: 'x',
          olusturma: DateTime.utc(2026, 2, 3));
      final b = Musteri.fromMap(a.toMap());
      expect(b.ad, 'Ayşe');
      expect(b.telefon, '0555 123 45 67');
      expect(b.tur, 'kiraci');
      expect(b.asama, 'pazarlik');
      expect(b.olusturma, DateTime.utc(2026, 2, 3));
    });

    test('Talep gidiş-dönüş, boş bütçe null kalır', () {
      final a = Talep(musteriId: 2, butceMax: 4200000, ilce: 'Çankaya', odaMin: 3, m2Min: 100.5);
      final b = Talep.fromMap(a.toMap());
      expect(b.musteriId, 2);
      expect(b.butceMin, isNull);
      expect(b.butceMax, 4200000);
      expect(b.ilce, 'Çankaya');
      expect(b.odaMin, 3);
      expect(b.m2Min, 100.5);
      expect(b.islem, 'satilik');
    });

    test('Hatirlatici gidiş-dönüş, yapıldı bayrağı korunur', () {
      final a = Hatirlatici(
          musteriId: 2, zaman: DateTime.utc(2026, 12, 20, 10), metin: 'Ara', yapildi: true);
      final b = Hatirlatici.fromMap(a.toMap());
      expect(b.yapildi, isTrue);
      expect(b.zaman, DateTime.utc(2026, 12, 20, 10));
      expect(b.metin, 'Ara');
    });

    test('DegerlemeKaydi gidiş-dönüş', () {
      final a = DegerlemeKaydi(
          mulkId: 3, alt: 4.8e6, orta: 5e6, ust: 5.1e6, guven: 91, aciklama: 'x',
          tarih: DateTime.utc(2026, 12, 1));
      final b = DegerlemeKaydi.fromMap(a.toMap());
      expect(b.alt, 4.8e6);
      expect(b.orta, 5e6);
      expect(b.ust, 5.1e6);
      expect(b.guven, 91);
      expect(b.mulkId, 3);
    });

    test('Aktivite notu aciklama sütununa yazılır', () {
      final a = Aktivite(musteriId: 2, tur: 'arama', not: 'Görüştük');
      expect(a.toMap()['aciklama'], 'Görüştük');
      expect(Aktivite.fromMap(a.toMap()).not, 'Görüştük');
    });
  });

  group('arama ve sınırlar', () {
    test('Türkçe arama: İ, ı, büyük harf ve noktasız yazım', () {
      expect(trContains('İlker Yılmaz', 'ilker'), isTrue);
      expect(trContains('ŞİŞLİ', 'şişli'), isTrue);
      expect(trContains('Kadıköy', 'KADIKÖY'), isTrue);
      expect(trContains('Çankaya', 'cankaya'), isTrue);
      expect(trContains('Çankaya', 'ankara'), isFalse);
      expect(trContains('', 'a'), isFalse);
      expect(trContains('abc', ''), isTrue);
    });

    test('ücretsiz mülk sınırı kapanmış işleri saymaz', () {
      final liste = <Mulk>[
        for (var i = 0; i < AppState.freeMulkLimit - 1; i++) Mulk(durum: 'aktif'),
        for (var i = 0; i < 20; i++) Mulk(durum: 'satildi'),
        for (var i = 0; i < 3; i++) Mulk(durum: 'kiralandi'),
      ];
      expect(AppState.mulkLimitiDoldu(liste), isFalse);
      liste.add(Mulk(durum: 'aktif'));
      expect(AppState.mulkLimitiDoldu(liste), isTrue);
    });

    test('pasif mülkler sınıra dahildir', () {
      final liste = [for (var i = 0; i < AppState.freeMulkLimit; i++) Mulk(durum: 'pasif')];
      expect(AppState.mulkLimitiDoldu(liste), isTrue);
    });
  });
}
