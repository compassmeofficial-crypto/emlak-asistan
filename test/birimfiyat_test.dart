import 'dart:io';

import 'package:emlak_asistan/birimfiyat.dart';
import 'package:emlak_asistan/il_merkezleri.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final v = BirimFiyatVeri.coz(File('assets/data/birimfiyat.json').readAsStringSync());
  DevletTahmini t(String il, String tur, String islem) =>
      devletTahmini(v, il: il, tur: tur, islem: islem);

  group('Villa, otel, tarla en yakın veri grubuna bağlanır', () {
    test('villa satılık = daire verisi, kaynağı "yaklaşık" der', () {
      final d = t('İstanbul', 'daire', 'satilik');
      final v1 = t('İstanbul', 'villa', 'satilik');
      expect(v1.birim, d.birim);
      expect(v1.kaynak, contains('yaklaşık'));
      expect(d.kaynak, isNot(contains('yaklaşık')));
    });

    test('otel satılık = işyeri verisi; tarla = arsa gibi veri yok', () {
      expect(t('İstanbul', 'otel', 'satilik').birim,
          t('İstanbul', 'isyeri', 'satilik').birim);
      expect(t('İstanbul', 'tarla', 'satilik').birim, isNull);
    });
  });

  group('Gerçek TCMB verisi: iller farklı fiyatlıdır', () {
    test('Türkiye, İstanbul, Muğla ve Van aynı değildir', () {
      final tr = t('Türkiye', 'daire', 'satilik').birim!;
      final ist = t('İstanbul', 'daire', 'satilik').birim!;
      final mu = t('Muğla', 'daire', 'satilik').birim!;
      final van = t('Van', 'daire', 'satilik').birim!;
      expect({tr, ist, mu, van}.length, 4);
      expect(ist, 90739.7);
      expect(tr, 53847.6);
      expect(van, lessThan(tr));
      expect(ist, greaterThan(mu));
    });

    test('İstanbul daire satılık: dönem ve kaynak', () {
      final r = t('İstanbul', 'daire', 'satilik');
      expect(r.donem, '2026-Q3');
      expect(r.turkiyeOrtalamasi, isFalse);
    });

    test('yalnızca birim fiyat döner', () {
      final r = t('Ankara', 'daire', 'satilik');
      expect(r.birim, 49194.6);
    });

    test('kiralık daire birim kirası kullanılır', () {
      final r = t('Muğla', 'daire', 'kiralik');
      expect(r.birim, 383.36);
    });

    test('işyeri satılık dükkan serisini ve yıllık dönemi kullanır', () {
      final r = t('İstanbul', 'isyeri', 'satilik');
      expect(r.birim, 67603.44);
      expect(r.donem, '2025');
    });

    test('arsa için tahmin üretilmez, neden yazılır', () {
      final r = t('Muğla', 'arsa', 'satilik');
      expect(r.tamam, isFalse);
      expect(r.neden, contains('Arsa'));
    });

    test('kiralık işyeri için tahmin üretilmez', () {
      expect(t('İstanbul', 'isyeri', 'kiralik').tamam, isFalse);
    });

    test('verisi olmayan ilde (Hakkari) Türkiye ortalamasına düşer ve bildirir', () {
      final r = t('Hakkari', 'daire', 'satilik');
      expect(r.turkiyeOrtalamasi, isTrue);
      expect(r.ilAdi, 'Türkiye');
      expect(r.birim, 53847.6);
    });

    test('il adı büyük/küçük harf ve İ duyarsız aranır', () {
      expect(v.seri('bie_birimfiyat', 'istanbul')?.ilAdi, 'İstanbul');
    });

    test('81 il listelenir', () {
      expect(v.iller.length, 81);
      expect(v.iller, isNot(contains('Türkiye')));
    });
  });

  group('Nokta -> il', () {
    test('bilinen noktalar', () {
      expect(enYakinIl(41.00, 29.00), 'İstanbul');
      expect(enYakinIl(37.04, 27.43), 'Muğla'); // Bodrum
      expect(enYakinIl(36.20, 29.64), 'Antalya'); // Kaş
      expect(enYakinIl(38.43, 27.14), 'İzmir'); // Alsancak
      expect(enYakinIl(39.90, 32.86), 'Ankara'); // Çankaya
      expect(enYakinIl(41.00, 39.72), 'Trabzon');
      expect(enYakinIl(38.49, 43.38), 'Van');
      expect(enYakinIl(41.68, 26.56), 'Edirne');
    });

    test('her il merkezi kendi iline düşer', () {
      for (final m in ilMerkezleri) {
        expect(enYakinIl(m.$2, m.$3), m.$1);
      }
    });

    test('tablodaki her ilin TCMB serisi vardır; 81 il', () {
      expect(ilMerkezleri.length, 81);
      for (final m in ilMerkezleri) {
        expect(v.seri('bie_birimfiyat', m.$1), isNotNull, reason: m.$1);
      }
    });
  });

  group('Ayrıştırma (elle yazılmış küçük örnek)', () {
    test('üç aylık ve yıllık dönem metni olarak okunur', () {
      final k = BirimFiyatVeri.coz('{"cekilme":"2026-12-18","gruplar":{"bie_birimfiyat":['
          '{"kod":"A","ad":"X Konut Birim Fiyatları","veri":[["2026-Q2",100.0],["2026-Q3",110.0]]}],'
          '"bie_dbfy":[{"kod":"B","ad":"X Dükkan Birim Fiyatları","veri":[[2025,90.0]]}]}}');
      expect(k.seri('bie_birimfiyat', 'x')!.son, ('2026-Q3', 110.0));
      expect(k.seri('bie_dbfy', 'x')!.son, ('2025', 90.0));
    });
    test('bozuk JSON FormatException atar', () {
      expect(() => BirimFiyatVeri.coz('{"x":1}'), throwsFormatException);
    });
  });
}
