import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/screens/today_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await L.baslat();
    await L.sec('tr');
  });
  tearDown(() => L.sec('tr'));

  test('selamlama saat sınırları', () {
    String s(int saat, [int dk = 0]) => TodayScreen.selam(DateTime(2026, 12, 25, saat, dk));
    expect([s(0), s(0, 38), s(4, 59)], everyElement('İyi geceler'));
    expect([s(5), s(11, 59)], everyElement('Günaydın'));
    expect([s(12), s(17, 59)], everyElement('İyi günler'));
    expect([s(18), s(23, 59)], everyElement('İyi akşamlar'));
  });

  test('20 dilin hiçbirinde gece "günaydın" denmez', () async {
    for (final d in kDiller) {
      await L.sec(d.kod);
      final gece = TodayScreen.selam(DateTime(2026, 12, 25, 2));
      expect(gece, isNot(L.t('today.gunaydin')), reason: d.kod);
      expect(gece, isNot(contains('today.')), reason: d.kod);
    }
  });
}
