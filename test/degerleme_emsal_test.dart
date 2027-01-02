import 'dart:io';

import 'package:emlak_asistan/birimfiyat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final veri = BirimFiyatVeri.coz(File('assets/data/birimfiyat.json').readAsStringSync());
  final simdi = DateTime(2027, 1, 2);

  test('bir yıllık emsalin fiyatı ilin resmî verisiyle bugüne taşınır', () {
    final f = bugunePayi(veri, il: 'Muğla', tur: 'daire', islem: 'satilik', simdi: simdi)!;
    final s = veri.seri('bie_birimfiyat', 'Muğla')!;
    final eski = s.veri.firstWhere((x) => x.$1 == '2026-Q1').$2; // 365 gün önce: 2 Ocak 2026
    expect(f(365), closeTo(s.son!.$2 / eski, 1e-9));
    expect(f(365), greaterThan(1));
    expect(f(0), 1);
  });

  test('arsa ve işyerinde konut verisiyle taşıma yapılmaz, kirada kira serisi kullanılır', () {
    expect(bugunePayi(veri, il: 'Muğla', tur: 'arsa', islem: 'satilik', simdi: simdi), isNull);
    expect(bugunePayi(veri, il: 'Muğla', tur: 'isyeri', islem: 'satilik', simdi: simdi), isNull);
    final k = bugunePayi(veri, il: 'Muğla', tur: 'daire', islem: 'kiralik', simdi: simdi)!;
    final s = veri.seri('bie_bk', 'Muğla')!;
    expect(k(365), closeTo(s.son!.$2 / s.veri.firstWhere((x) => x.$1 == '2026-Q1').$2, 1e-9));
  });
}
