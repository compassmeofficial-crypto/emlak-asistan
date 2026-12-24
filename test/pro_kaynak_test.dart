// Program Pro'yu eşleşen telefondan alır: 7 gün geçerli, telefon Pro'dan çıkarsa hemen düşer.
import 'package:emlak_asistan/pro_kaynak.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final simdi = DateTime(2027, 6, 1);

  test('Pro telefon: 7 gün geçerli', () {
    final ayar = <String, String>{'pro_tel': ProKaynak.telefonBildirdi({}, 'tel1', true, simdi)!};
    expect(ProKaynak.telefondan(ayar, simdi.add(const Duration(days: 6))), isTrue);
    expect(ProKaynak.telefondan(ayar, simdi.add(const Duration(days: 8))), isFalse);
  });

  test('telefon Pro değilim derse hemen düşer; aynı durum 12 saatte bir yazılır', () {
    final ayar = <String, String>{'pro_tel': ProKaynak.telefonBildirdi({}, 'tel1', true, simdi)!};
    expect(ProKaynak.telefonBildirdi(ayar, 'tel1', true, simdi.add(const Duration(hours: 1))), isNull);
    ayar['pro_tel'] = ProKaynak.telefonBildirdi(ayar, 'tel1', false, simdi.add(const Duration(hours: 1)))!;
    expect(ProKaynak.telefondan(ayar, simdi.add(const Duration(hours: 2))), isFalse);
  });

  test('ücretsiz telefon Pro açmaz; bozuk kayıt sorun çıkarmaz', () {
    expect(ProKaynak.telefondan({'pro_tel': ProKaynak.telefonBildirdi({}, 't', false, simdi)!}, simdi), isFalse);
    expect(ProKaynak.telefondan({'pro_tel': 'bozuk'}, simdi), isFalse);
    expect(ProKaynak.telefondan({}, simdi), isFalse);
  });
}
