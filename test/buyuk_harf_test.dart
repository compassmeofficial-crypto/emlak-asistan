import 'package:emlak_asistan/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('başlıklarda Türkçe i harfi İ olur', () {
    expect(L.kod, 'tr');
    expect(L.buyuk('Analiz'), 'ANALİZ');
    expect(L.buyuk('Canlı piyasa'), 'CANLI PİYASA');
  });
}
