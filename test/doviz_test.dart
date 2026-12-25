import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:emlak_asistan/doviz.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';

const _ornek = '''<?xml version="1.0" encoding="UTF-8"?>
<Tarih_Date Tarih="18.12.2026" Date="12/18/2026" Bulten_No="2026/240">
<Currency CrossOrder="0" Kod="USD" CurrencyCode="USD"><Unit>1</Unit><Isim>ABD DOLARI</Isim><ForexBuying>42.1000</ForexBuying><ForexSelling>42.5000</ForexSelling></Currency>
<Currency CrossOrder="9" Kod="EUR" CurrencyCode="EUR"><Unit>1</Unit><Isim>EURO</Isim><ForexBuying>49.0000</ForexBuying><ForexSelling>50.0000</ForexSelling></Currency>
<Currency CrossOrder="13" Kod="JPY" CurrencyCode="JPY"><Unit>100</Unit><Isim>JAPON YENİ</Isim><ForexBuying>27.0</ForexBuying><ForexSelling>28.0</ForexSelling></Currency>
</Tarih_Date>''';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await L.baslat();
  });

  test('TCMB kur dosyası okunur, birim 100 olan bölünür', () {
    final (m, tarih) = Doviz.coz(_ornek);
    expect(tarih, '18.12.2026');
    expect(m['USD'], 42.5);
    expect(m['EUR'], 50.0);
    expect(m['JPY'], closeTo(0.28, 1e-9));
  });

  test('döviz karşılığı bine yuvarlanır; vatandaşlık eşiği 400.000 USD', () {
    Doviz.kurlar = {'USD': 42.5, 'EUR': 50.0};
    expect(Doviz.karsilik(5250000, kod: 'EUR'), contains('105'));
    expect(Doviz.karsilik(5250000, kod: 'TRY'), isNull);
    expect(Doviz.karsilik(15000, kod: 'USD'), contains('350')); // kira: 10'a yuvarlanır
    bool esikte(double usd, {String tur = 'daire', String islem = 'satilik'}) =>
        Doviz.vatandaslikEsiginde(Mulk(fiyat: usd * 42.5, tur: tur, islem: islem));
    for (final t in mulkTurleri.keys) {
      expect(esikte(400000, tur: t), t != 'arsa' && t != 'tarla', reason: t);
    }
    expect(esikte(399000), isFalse);
    expect(esikte(500000, islem: 'kiralik'), isFalse);
    Doviz.kurlar = {};
  });

  test('Truncgil JSON\'u (eski ve v4 biçimi) TL kuruna çevrilir', () {
    final eski = Doviz.truncgilCoz(
        '{"Update_Date":"2026-12-21 02:10:00","USD":{"Alış":"42,1000","Satış":"42,2500","Tür":"Döviz"},'
        '"EUR":{"Alış":"49,10","Satış":"49,30"},"GBP":{"Satış":"56,40"},"RUB":{"Satış":"0,5300"}}');
    expect(eski['USD'], 42.25);
    expect(eski['EUR'], 49.3);
    expect(eski['RUB'], 0.53);
    final v4 = Doviz.truncgilCoz('{"USD":{"Type":"Currency","Buying":42.1,"Selling":42.25},"GBP":{"Selling":"1.056,40"}}');
    expect(v4['USD'], 42.25);
    expect(v4['GBP'], 1056.4);
    expect(Doviz.truncgilCoz('bozuk'), isEmpty);
  });

  test('anlık kaynak susunca günlük kura ne zaman geçilir', () {
    final t = DateTime(2026, 12, 25, 12);
    DateTime once(int dk) => t.subtract(Duration(minutes: dk));
    bool g({bool kur = true, DateTime? anlik, DateTime? deneme}) =>
        Doviz.gunlukGerek(t, kurVar: kur, sonAnlik: anlik, sonDeneme: deneme);
    expect(g(kur: false), isTrue);
    expect(g(kur: false, deneme: once(0)), isFalse);
    expect(g(kur: false, deneme: once(2)), isTrue);
    expect(g(), isTrue, reason: 'telefonda eski kur var, bu açılışta anlık kur alınamadı');
    expect(g(anlik: once(5)), isFalse, reason: 'kısa kesintide anlık kur ve altın ekranda kalır');
    expect(g(anlik: once(61)), isTrue);
    expect(g(anlik: once(90), deneme: once(10)), isFalse);
  });

  test('yedek kaynak JSON\'u TL karşılığına çevrilir', () {
    final k = Doviz.yedekCoz('{"result":"success","rates":{"USD":1,"TRY":42.0,"EUR":0.84,"GBP":0.75,"RUB":80}}');
    expect(k['USD'], 42.0);
    expect(k['EUR'], closeTo(50.0, 1e-9));
    expect(k['RUB'], closeTo(0.525, 1e-9));
    expect(Doviz.yedekCoz('bozuk'), isEmpty);
  });

  test('Truncgil altın fiyatları (anahtar ya da ad ile) okunur', () {
    final eski = Doviz.truncgilCoz(
        '{"USD":{"Satış":"42,25"},"gram-altin":{"Alış":"5.990,10","Satış":"6.012,34"},"ceyrek-altin":{"Satış":"9.850,00"}}');
    expect(eski['GRAM'], 6012.34);
    expect(eski['CEYREK'], 9850.0);
    final v4 = Doviz.truncgilCoz('{"USD":{"Selling":42.25},"XYZ":{"Name":"Gram Altın","Selling":6012.34}}');
    expect(v4['GRAM'], 6012.34);
    expect(v4['CEYREK'], isNull);
  });
}
