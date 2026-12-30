// Yayın akışı: kaynakların başlıkları doğru süzülüyor mu (internete çıkmadan, örnek yanıtlarla).
import 'package:emlak_asistan/masaustu/yayin_akisi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('emlakla ilgili başlıklar seçilir, diğerleri atlanır', () {
    expect(emlakIlgili('Bu yıl kentsel dönüşüm kaynağı 8 katına çıktı'), isTrue);
    expect(emlakIlgili('Kira artışında yeni dönem'), isTrue);
    expect(emlakIlgili("Planlı Alanlar İmar Yönetmeliği'nde düzenlemeler yapıldı"), isTrue);
    for (final x in [
      'Motorlu kara taşıtlarının kiralanması hakkında yönetmelik değişti',
      'Araç kiralama sektörü büyüyor',
      'Kiralık araç fiyatları arttı',
      'Kira sertifikası ihracı tamamlandı',
      'Filo kiralama şirketleri büyüdü',
    ]) {
      expect(emlakIlgili(x), isFalse, reason: x);
    }
    for (final x in [
      'Kiralık konut fiyatları arttı',
      'Araç sahiplerine ve kiracılara müjde',
      'Konut kiraları ve araç kiralama ücretleri arttı',
      'Kiralanan ev için yeni dönem',
      'Taşınmazların kiralanması yönetmeliği',
    ]) {
      expect(emlakIlgili(x), isTrue, reason: x);
    }
    expect(emlakIlgili('Otomotiv ihracatı rekor kırdı'), isFalse);
    expect(emlakIlgili('Trump imzayı atarsa Pekin kozunu oynayacak'), isFalse);
    expect(emlakIlgili('Mimarlar odası açıklama yaptı'), isFalse);
    expect(emlakIlgili("TOKİ'den 3 ilde 70 konut"), isTrue);
    expect(haberTuru('Konut satışları kasımda yüzde 12 arttı'), 'piyasa');
    expect(haberTuru('Kiracılara yeni hak'), 'haber');
  });

  test('RSS: başlık, bağlantı ve tarih okunur; HTML kodları çözülür', () {
    const xml = '''<rss><channel><title>AA</title>
<item><link>https://www.aa.com.tr/tr/ekonomi/konut/1</link>
<title>Konut kredisi faizleri d&#252;şt&#252;</title><pubDate>Thu, 24 Dec 2026 12:33:35 +0300</pubDate></item>
<item><link>https://www.aa.com.tr/tr/ekonomi/oto/2</link><title>Otomobil satışları</title></item>
<item><link>javascript:alert(1)</link><title>Kira haberi</title></item>
</channel></rss>''';
    final l = rssCoz(xml, 'Anadolu Ajansı');
    expect(l, hasLength(1));
    expect(l.single.baslik, 'Konut kredisi faizleri düştü');
    expect(l.single.tur, 'piyasa');
    expect(l.single.tarih.day, 24);
  });

  test('TRT akışı: göreli bağlantı tamamlanır, haber metni alınmaz', () {
    const xml = '''<haberler><haber>
<haber_manset><![CDATA[Planlı Alanlar İmar Yönetmeliği'nde düzenlemeler yapıldı]]></haber_manset>
<haber_link>haber/ekonomi/planli-alanlar-967736.html</haber_link>
<haber_metni><![CDATA[<p>uzun metin</p>]]></haber_metni>
<haber_tarihi>Thu, 2026-12-24 10:19:00</haber_tarihi></haber></haberler>''';
    final l = trtCoz(xml);
    expect(l.single.adres, 'https://www.trthaber.com/haber/ekonomi/planli-alanlar-967736.html');
    expect(l.single.tarih, DateTime(2026, 12, 24, 10, 19));
    expect(l.single.toJson().toString(), isNot(contains('uzun metin')));
  });

  test('Ticaret Bakanlığı: tarih ayrılır, büyük harf başlık okunur hale gelir', () {
    const html = '<a href="/haberler/guvenli-odeme">TAŞINMAZ SATIŞLARINDA GÜVENLİ ÖDEME SİSTEMİ 30 Kasım 2026</a>'
        '<a href="/haberler/makedonya">Ticaret Bakanı Kuzey Makedonya’da 22 Aralık 2026</a>';
    final l = ticaretCoz(html);
    expect(l, hasLength(1));
    expect(l.single.baslik, 'Taşınmaz satışlarında güvenli ödeme sistemi');
    expect(l.single.tarih, DateTime(2026, 11, 30));
    expect(l.single.adres, 'https://ticaret.gov.tr/haberler/guvenli-odeme');
  });

  test('Resmî Gazete: yalnızca ilgili maddeler, tarih adresten', () {
    const html = '<div class="fihrist-item mb-1"><a href="https://www.resmigazete.gov.tr/eskiler/2026/12/20261224-3.htm">'
        '–– Tapu Planları Tüzüğünde Değişiklik</a></div>'
        '<div class="fihrist-item mb-1"><a href="https://www.resmigazete.gov.tr/eskiler/2026/12/20261224-4.pdf">'
        '–– Serbest Ticaret Anlaşması</a></div>';
    final l = resmiGazeteCoz(html);
    expect(l.single.baslik, 'Tapu Planları Tüzüğünde Değişiklik');
    expect(l.single.tarih, DateTime(2026, 12, 24));
  });

  test('aynı başlık bir kez, 7 günden eski haber atılır', () {
    final s = DateTime(2026, 12, 24);
    Haber h(String b, int gun) =>
        Haber(tur: 'haber', baslik: b, kaynak: 'x', adres: 'https://a.b', tarih: s.subtract(Duration(days: gun)));
    final l = birlestir([
      h('Bu yıl kentsel dönüşüm kaynağı 8 katına çıktı', 0),
      h('Kentsel dönüşüm kaynağı 8 katına çıktı', 0),
      h('Kentsel dönüşüm için ayrılan kaynak bu yıl 8 katına çıktı', 0),
      h('KİRA ARTIŞINDA YENİ DÖNEM', 1),
      h('Kira artışında yeni dönem!', 1),
      h('Eski konut haberi', 9),
    ], s);
    expect(l.map((e) => e.baslik), ['Bu yıl kentsel dönüşüm kaynağı 8 katına çıktı', 'KİRA ARTIŞINDA YENİ DÖNEM']);
  });
}
