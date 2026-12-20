import 'package:emlak_asistan/ilan_metni.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

Mulk daire() => Mulk(
      baslik: 'Deniz manzaralı 3+1',
      il: 'İstanbul',
      ilce: 'Kadıköy',
      mahalle: 'Caferağa',
      m2: 120,
      oda: 3,
      kat: 4,
      toplamKat: 8,
      binaYasi: 5,
      asansor: true,
      otopark: true,
      fiyat: 5250000,
      notlar: 'Sahibi pazarlıkta esnek değil, tel 0555',
      ada: '123',
      parsel: '45',
    );

void main() {
  group('tlMetin', () {
    test('binlik ayraç nokta, sonunda ₺', () {
      expect(IlanMetni.tlMetin(5250000), '5.250.000 ₺');
      expect(IlanMetni.tlMetin(999), '999 ₺');
      expect(IlanMetni.tlMetin(1000), '1.000 ₺');
      expect(IlanMetni.tlMetin(12500), '12.500 ₺');
    });
    test('kuruş yuvarlanır', () {
      expect(IlanMetni.tlMetin(1999.6), '2.000 ₺');
    });
  });

  group('olustur', () {
    test('satılık daire tam metin', () {
      final t = IlanMetni.olustur(daire(),
          danisman: 'Ayşe Kaya', ofis: 'Kaya Emlak', telefon: '0532 111 22 33', imza: false);
      expect(t, [
        '🏠 Deniz manzaralı 3+1',
        '📍 Caferağa, Kadıköy, İstanbul',
        '💰 5.250.000 ₺',
        '📐 120 m² · 3 oda · 4. kat (8 katlı)',
        '🏢 Bina yaşı 5 · Asansör · Otopark',
        '',
        '📞 Ayşe Kaya · Kaya Emlak · 0532 111 22 33',
      ].join('\n'));
    });

    test('kiralık fiyat aylık gösterilir', () {
      final m = daire()..islem = 'kiralik'..fiyat = 35000;
      final t = IlanMetni.olustur(m, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t, contains('💰 35.000 ₺ / ay'));
    });

    test('dahili notlar ve ada/parsel metne girmez', () {
      final t = IlanMetni.olustur(daire(), danisman: 'A', ofis: '', telefon: '', imza: false);
      expect(t, isNot(contains('pazarlık')));
      expect(t, isNot(contains('0555')));
      expect(t, isNot(contains('123')));
      expect(t, isNot(contains('parsel')));
    });

    test('arsada oda, kat ve bina yaşı yazılmaz', () {
      final m = Mulk(baslik: 'İmarlı arsa', tur: 'arsa', ilce: 'Silivri', il: 'İstanbul', m2: 500, fiyat: 2000000);
      final t = IlanMetni.olustur(m, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t, contains('📐 500 m²'));
      expect(t, isNot(contains('oda')));
      expect(t, isNot(contains('kat')));
      expect(t, isNot(contains('Bina yaşı')));
    });

    test('kat: bodrum ve zemin, toplam kat yoksa parantez yok', () {
      final b = daire()..kat = -1..toplamKat = null;
      expect(IlanMetni.olustur(b, danisman: '', ofis: '', telefon: '', imza: false),
          contains('Bodrum kat'));
      final z = daire()..kat = 0;
      expect(IlanMetni.olustur(z, danisman: '', ofis: '', telefon: '', imza: false),
          contains('Zemin kat (8 katlı)'));
      final k = daire()..toplamKat = null;
      final t = IlanMetni.olustur(k, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t, contains('4. kat'));
      expect(t, isNot(contains('katlı')));
    });

    test('özellik yoksa o satır eklenmez; yaş 0 sıfır bina', () {
      final m = daire()..asansor = false..otopark = false..binaYasi = 0;
      final t = IlanMetni.olustur(m, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t, contains('🏢 Sıfır bina'));
      expect(t, isNot(contains('Asansör')));
      expect(t, isNot(contains('Otopark')));
    });

    test('boş konum ve boş iletişim satırları atlanır', () {
      final m = Mulk(baslik: 'Daire', m2: 80, oda: 2, fiyat: 1000000);
      final t = IlanMetni.olustur(m, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t, isNot(contains('📍')));
      expect(t, isNot(contains('📞')));
      expect(t.endsWith('\n'), isFalse);
    });

    test('iletişimde yalnız dolu alanlar birleşir', () {
      final t = IlanMetni.olustur(daire(), danisman: 'Ayşe', ofis: '', telefon: '0532', imza: false);
      expect(t, contains('📞 Ayşe · 0532'));
    });

    test('ücretsiz planda imza eklenir, Pro\'da eklenmez', () {
      final f = IlanMetni.olustur(daire(), danisman: '', ofis: '', telefon: '', imza: true);
      expect(f.trimRight().endsWith(IlanMetni.imzaMetni), isTrue);
      final p = IlanMetni.olustur(daire(), danisman: '', ofis: '', telefon: '', imza: false);
      expect(p, isNot(contains(IlanMetni.imzaMetni)));
    });

    test('başlık boşsa tür ve ilçeden üretilir', () {
      final m = daire()..baslik = '';
      final t = IlanMetni.olustur(m, danisman: '', ofis: '', telefon: '', imza: false);
      expect(t.split('\n').first, '🏠 Satılık Daire · Kadıköy');
    });
  });
}
