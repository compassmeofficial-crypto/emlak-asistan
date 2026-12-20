import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:emlak_asistan/doviz.dart';
import 'package:emlak_asistan/l10n.dart';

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
    expect(Doviz.vatandasligaUygun(400000 * 42.5, 'satilik'), isTrue);
    expect(Doviz.vatandasligaUygun(399000 * 42.5, 'satilik'), isFalse);
    expect(Doviz.vatandasligaUygun(500000 * 42.5, 'kiralik'), isFalse);
    Doviz.kurlar = {};
  });

  test('anlık dolar kuru diğer kurları TCMB çapraz oranıyla ölçekler', () {
    final k = Doviz.anlikKurlar({'USD': 40.0, 'EUR': 46.0}, 42.0);
    expect(k['USD'], 42.0);
    expect(k['EUR'], closeTo(48.3, 1e-9));
  });

  test('yedek kaynak JSON\'u TL karşılığına çevrilir', () {
    final k = Doviz.yedekCoz('{"result":"success","rates":{"USD":1,"TRY":42.0,"EUR":0.84,"GBP":0.75,"RUB":80}}');
    expect(k['USD'], 42.0);
    expect(k['EUR'], closeTo(50.0, 1e-9));
    expect(k['RUB'], closeTo(0.525, 1e-9));
    expect(Doviz.yedekCoz('bozuk'), isEmpty);
  });
}
