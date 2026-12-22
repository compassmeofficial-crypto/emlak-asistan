import 'package:emlak_asistan/bildirim.dart';
import 'package:emlak_asistan/ilan_ayikla.dart';
import 'package:emlak_asistan/kira.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/toplu_mesaj_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('tr'));
  group('Kira', () {
    final k = Kira(id: 1, kiraciAd: 'Elif Yıldız', aylik: 38000, odemeGunu: 5, baslangic: DateTime(2026, 3, 1));

    test('bu ayın durumu', () {
      expect(k.buAy(DateTime(2026, 12, 3)).durum, 'bekliyor');
      expect(k.buAy(DateTime(2026, 12, 3)).gun, 2);
      expect(k.buAy(DateTime(2026, 12, 22)).durum, 'gecikti');
      expect(k.buAy(DateTime(2026, 12, 22)).gun, 17);
      k.odenenler.add('2026-12');
      expect(k.buAy(DateTime(2026, 12, 22)).durum, 'odendi');
      k.odenenler.remove('2026-12');
    });

    test('geciken aylar başlangıçtan sayılır', () {
      final g = Kira(aylik: 1000, odemeGunu: 10, baslangic: DateTime(2026, 10, 1), odenenler: {'2026-10'});
      expect(g.gecikenAylar(DateTime(2026, 12, 22)).map(Kira.ayOf), ['2026-11', '2026-12']);
      expect(g.gecikenTutar(DateTime(2026, 12, 22)), 2000);
      expect(g.gecikenAylar(DateTime(2026, 12, 9)).map(Kira.ayOf), ['2026-11']);
    });

    test('kısa ayda ödeme günü ayın son günü olur', () {
      final s = Kira(odemeGunu: 31, baslangic: DateTime(2026, 1, 1));
      expect(s.vade(2026, 2), DateTime(2026, 2, 28));
    });

    test('bitişten sonra kapsamaz, artış tarihi yıl dönümü', () {
      final b = Kira(baslangic: DateTime(2026, 3, 1), bitis: DateTime(2027, 2, 28));
      expect(b.kapsar(2027, 2), isTrue);
      expect(b.kapsar(2027, 3), isFalse);
      expect(b.artisTarihi(DateTime(2026, 12, 22)), DateTime(2027, 3, 1));
      expect(Kira(aylik: 38000).enFazlaYeniKira(31.13), 49829);
    });

    test('harita gidiş dönüş', () {
      final m = Kira.fromMap(k.toMap()..['odenenler'] = '["2026-03","2026-04"]');
      expect(m.odenenler, {'2026-03', '2026-04'});
      expect(m.aylik, 38000);
      expect(m.odemeGunu, 5);
    });

    test('bildirim: ödeme günü ve gecikme', () {
      final p = Bildirimler.plan(const [], const [], 60, DateTime(2026, 12, 3, 12), kiralar: [k]);
      expect(p.single.zaman, DateTime(2026, 12, 5, 10));
      final p2 = Bildirimler.plan(const [], const [], 60, DateTime(2026, 12, 6, 12), kiralar: [k]);
      expect(p2.single.zaman, DateTime(2026, 12, 8, 10));
      final p3 = Bildirimler.plan(const [], const [], 60, DateTime(2026, 12, 22, 12), kiralar: [k]);
      expect(p3.single.zaman, DateTime(2027, 1, 5, 10));
    });
  });

  group('İlan ayıklama', () {
    const sahibinden = '''SAHİBİNDEN'DEN
MODA'DA DENİZ MANZARALI 3+1 120 M2
12.500.000 TL
İstanbul / Kadıköy / Caferağa Mh.
İlan No 1234567890
İlan Tarihi 18 Aralık 2026
Emlak Tipi Satılık Daire
m² (Brüt) 120
m² (Net) 105
Oda Sayısı 3+1
Bina Yaşı 8
Bulunduğu Kat 5
Kat Sayısı 8
Isıtma Kombi (Doğalgaz)
Asansör Var
Otopark Açık Otopark
Ada No 412
Parsel No 18''';

    test('sahibinden metni', () {
      final b = IlanAyikla.coz(sahibinden);
      expect(b.baslik, "Moda'da Deniz Manzaralı 3+1 120 M2");
      expect(b.fiyat, 12500000);
      expect(b.il, 'İstanbul');
      expect(b.ilce, 'Kadıköy');
      expect(b.mahalle, 'Caferağa');
      expect(b.m2, 120);
      expect(b.oda, 3);
      expect(b.binaYasi, 8);
      expect(b.kat, 5);
      expect(b.toplamKat, 8);
      expect(b.asansor, isTrue);
      expect(b.otopark, isTrue);
      expect(b.islem, 'satilik');
      expect(b.tur, 'daire');
      expect(b.ada, '412');
      expect(b.parsel, '18');
      expect(b.dolu, IlanBilgi.toplam);
    });

    test('iki noktalı ve kiralık ilan', () {
      final b = IlanAyikla.coz('''Çankaya'da kiralık ofis katı
Fiyat: 45.000 TL
İl: Ankara
İlçe: Çankaya
Mahalle: Kızılay Mahallesi
Brüt m2: 210
Bulunduğu Kat: Zemin
Asansör: Yok''');
      expect(b.islem, 'kiralik');
      expect(b.tur, 'isyeri');
      expect(b.fiyat, 45000);
      expect(b.il, 'Ankara');
      expect(b.ilce, 'Çankaya');
      expect(b.mahalle, 'Kızılay');
      expect(b.m2, 210);
      expect(b.kat, 0);
      expect(b.asansor, isFalse);
      expect(b.baslik, "Çankaya'da kiralık ofis katı");
    });

    test('m² işareti ve metindeki "arsa payı" türü bozmaz', () {
      final b = IlanAyikla.coz('''Göztepe'de satılık 3+1 daire
135 m² · 9.750.000 TL
Arsa payı tapuda ayrılmış, bağımsız salon''');
      expect(b.m2, 135);
      expect(b.tur, 'daire');
      expect(b.islem, 'satilik');
    });

    test('boş metin hiçbir alanı doldurmaz', () {
      expect(IlanAyikla.coz('merhaba').dolu, 0);
    });
  });

  test('toplu mesaj alanları doldurulur', () {
    final m = Mulk(baslik: 'Moda 3+1', ilce: 'Kadıköy', fiyat: 12500000);
    final t = topluMesajDoldur(
      'Merhaba {ad}, {ilce}: {mulk} {fiyat}. {danisman}',
      k: Musteri(ad: 'Zeynep Aras'),
      mulk: m,
      danisman: 'Aysel',
    );
    expect(t, startsWith('Merhaba Zeynep, Kadıköy: Moda 3+1 '));
    expect(t, endsWith('. Aysel'));
    expect(topluMesajDoldur('Merhaba {ad} {mulk}.', k: Musteri(ad: 'Ali'), danisman: ''), 'Merhaba Ali .');
  });
}
