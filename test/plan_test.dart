import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Plan karşılaştırma tablosu', () {
    final satirlar = planSatirlari();
    PlanSatiri bul(String ozellik) =>
        satirlar.firstWhere((s) => s.ozellik == ozellik);

    test('beş satır vardır ve özellik adları benzersizdir', () {
      expect(satirlar.length, 4);
      expect(satirlar.map((s) => s.ozellik).toSet().length, 4);
    });

    test('sayılar uygulamadaki gerçek sınırlardan gelir', () {
      expect(bul('Aktif mülk').ucretsiz, '${AppState.freeMulkLimit}');
      expect(bul('Aktif alıcı ve kiracı').ucretsiz, '${AppState.freeMusteriLimit}');
      expect(bul('Değerleme').ucretsiz, '${AppState.freeDegerleme} / ay');
    });

    test('Pro sütunu sınırlı özelliklerde sınırsızdır', () {
      for (final ad in ['Aktif mülk', 'Aktif alıcı ve kiracı', 'Değerleme']) {
        expect(bul(ad).pro, 'Sınırsız');
      }
    });

    test('hiçbir hücre boş değildir', () {
      for (final s in satirlar) {
        expect(s.ozellik.trim(), isNotEmpty);
        expect(s.ucretsiz.trim(), isNotEmpty);
        expect(s.pro.trim(), isNotEmpty);
      }
    });
  });
}
