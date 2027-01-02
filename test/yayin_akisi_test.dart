// Yayın akışı: kaynakların başlıkları doğru süzülüyor mu (internete çıkmadan, örnek yanıtlarla).
import 'package:emlak_asistan/masaustu/yayin_akisi.dart';
import 'package:flutter/material.dart';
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

  Haber kh(String b, {String tur = 'haber', DateTime? t}) =>
      Haber(tur: tur, baslik: b, kaynak: 'x', adres: 'https://a.b', tarih: t ?? DateTime(2027, 1, 1, 9));

  test('kritik: yasa ve mevzuat değişikliği seçilir, söylenti ve piyasa haberi seçilmez', () {
    for (final x in [
      'Tapuda Güvenli Ödeme Sistemi zorunlu oldu',
      'Satılık ilanlarda EİDS zorunlu oluyor',
      'Emlak satışında yeni düzenleme yürürlüğe girdi',
      "Kira düzenlemesi Resmi Gazete'de",
      "Planlı Alanlar İmar Yönetmeliği'nde değişiklik",
    ]) {
      expect(kritikHaber(kh(x)), isTrue, reason: x);
    }
    for (final x in [
      'Konut satışları kasımda yüzde 12 arttı',
      'Güvenli ödeme sistemi zorunlu mu?',
      'Kira için yeni kanun teklifi: zorunlu arabuluculuk değişiyor',
      'Kiracılar yeni düzenleme bekliyor',
      'TOKİ kura çekimi başladı',
    ]) {
      expect(kritikHaber(kh(x)), isFalse, reason: x);
    }
    expect(kritikHaber(kh('Taşınmaz Ticareti Hakkında Yönetmelikte Değişiklik Yapılmasına Dair Yönetmelik', tur: 'mevzuat')), isTrue);
    expect(kritikHaber(kh('Bazı Taşınmazların 2942 Sayılı Kamulaştırma Kanunu Uyarınca Acele Kamulaştırılması Hakkında Karar', tur: 'mevzuat')), isFalse);
  });

  test('sabit haber yayın günü dahil 7 gün durur, Resmî Gazete öndedir, en çok 3 tane', () {
    final h = kh('Tapuda Güvenli Ödeme Sistemi zorunlu oldu');
    expect(sabitHaberler([h], DateTime(2027, 1, 1, 10)), [h]);
    expect(sabitHaberler([h], DateTime(2027, 1, 7, 23, 59)), [h]);
    expect(sabitHaberler([h], DateTime(2027, 1, 8)), isEmpty);
    final rg = kh('Tapu Planları Tüzüğünde Değişiklik', tur: 'mevzuat', t: DateTime(2027, 1, 1));
    final l = sabitHaberler([h, h, h, rg], DateTime(2027, 1, 2));
    expect(l, hasLength(3));
    expect(l.first, rg);
  });

  testWidgets('akış paneli: kritik haber kırmızı ünlemle başta, kısa ekranda taşma yok', (t) async {
    t.view.physicalSize = const Size(420, 620);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = DateTime.now();
    final bugun = DateTime(s.year, s.month, s.day);
    YayinAkisi.ornek.haberler = [
      kh('Konut satışları kasımda yüzde 11 azaldı', tur: 'piyasa', t: bugun),
      kh('Kiracılara taşınma desteği geliyor', t: bugun),
      for (final x in ['Tapuda Güvenli Ödeme Sistemi bugünden itibaren bütün taşınmaz satışlarında zorunlu oldu', 'EİDS zorunlu oldu', 'Kira kanunu yürürlüğe girdi'])
        kh(x, tur: 'bakanlik', t: bugun),
    ];
    await t.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: YayinAkisiPaneli(acik: true, onAcKapa: () {}, onHaber: (_) {})),
    ));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    expect(find.byIcon(Icons.error_rounded), findsNWidgets(3));
    final ust = t.getTopLeft(find.textContaining('Tapuda Güvenli')).dy;
    expect(ust, lessThan(t.getTopLeft(find.textContaining('Konut satışları').first).dy));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('akış kapalıyken sarı gündem notu durur, sayıları gösterir, tıklanınca açar', (t) async {
    t.view.physicalSize = const Size(300, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = DateTime.now(), bugun = DateTime(s.year, s.month, s.day);
    YayinAkisi.ornek.haberler = [
      kh('Tapuda Güvenli Ödeme Sistemi zorunlu oldu', tur: 'bakanlik', t: bugun),
      for (var i = 0; i < 11; i++) kh('Konut satışları arttı $i', t: bugun),
    ];
    var acildi = 0;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(children: [
          const Spacer(),
          YayinAkisiPaneli(acik: false, onAcKapa: () => acildi++, onHaber: (_) {}),
        ]),
      ),
    ));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('12'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await t.tap(find.text('12'));
    expect(acildi, 1);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
