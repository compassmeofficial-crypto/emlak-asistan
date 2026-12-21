import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:emlak_asistan/disa_aktar.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/sahip_raporu.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await L.baslat();
  });

  test('sahip raporu yalnızca bu mülkün son 30 gündeki gösterimlerini alır', () {
    final simdi = DateTime(2026, 12, 21, 12);
    final m = Mulk(id: 1, baslik: 'Daire');
    final l = [
      Randevu(id: 1, mulkId: 1, baslangic: DateTime(2026, 12, 15, 10)),
      Randevu(id: 2, mulkId: 1, baslangic: DateTime(2026, 11, 1, 10)), // 30 günden eski
      Randevu(id: 3, mulkId: 2, baslangic: DateTime(2026, 12, 16, 10)), // başka mülk
      Randevu(id: 4, mulkId: 1, baslangic: DateTime(2026, 12, 25, 10)), // gelecekte
      Randevu(id: 5, mulkId: 1, tur: 'arama', baslangic: DateTime(2026, 12, 18, 10)), // gösterim değil
      Randevu(id: 6, mulkId: 1, baslangic: DateTime(2026, 12, 20, 10)),
    ];
    expect(SahipRaporu.gosterimler(m, l, simdi).map((r) => r.id), [6, 1]);
  });

  test('CSV: BOM, noktalı virgül, başlık sayısı ve kaçış', () {
    final csv = DisaAktar.mulkCsv([
      Mulk(id: 1, baslik: 'Moda; deniz "manzaralı"', fiyat: 6500000, m2: 90, sahipMusteriId: 3),
    ], {3: 'Ayşe'});
    expect(csv.startsWith('\uFEFF'), isTrue);
    final satirlar = csv.substring(1).trim().split('\r\n');
    expect(satirlar, hasLength(2));
    expect(satirlar.first.split(';'), hasLength(17));
    expect(satirlar[1], startsWith('"Moda; deniz ""manzaralı"""'));
    expect(satirlar[1], contains('Ayşe'));
    final m = DisaAktar.musteriCsv([Musteri(ad: 'Ali', telefon: '0532')]);
    expect(m.substring(1).trim().split('\r\n').first.split(';'), hasLength(7));
  });
}
