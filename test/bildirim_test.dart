import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:emlak_asistan/bildirim.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await L.baslat();
  });

  final simdi = DateTime(2026, 12, 20, 12, 0);

  Randevu r(int id, DateTime t, {bool yapildi = false}) =>
      Randevu(id: id, baslik: 'Gösterim', baslangic: t, yapildi: yapildi);

  test('randevu seçilen süre kadar önce zamanlanır', () {
    final p = Bildirimler.plan([r(1, DateTime(2026, 12, 20, 15, 0))], [], 60, simdi);
    expect(p.length, 1);
    expect(p.first.zaman, DateTime(2026, 12, 20, 14, 0));
    expect(p.first.id, 1);
  });

  test('geçmiş, yapılmış ve kapalı durumda bildirim yok', () {
    final gecmis = r(1, DateTime(2026, 12, 20, 12, 30)); // 1 saat önce = geçmişte
    final yapildi = r(2, DateTime(2026, 12, 21, 10, 0), yapildi: true);
    expect(Bildirimler.plan([gecmis, yapildi], [], 60, simdi), isEmpty);
    expect(Bildirimler.plan([r(3, DateTime(2026, 12, 22, 10, 0))], [], 0, simdi), isEmpty);
  });

  test('hatırlatıcı kendi saatinde çalar ve randevu kimliğiyle çakışmaz', () {
    final h = Hatirlatici(id: 1, zaman: DateTime(2026, 12, 20, 18, 0), metin: 'Ara');
    final p = Bildirimler.plan([r(1, DateTime(2026, 12, 21, 10, 0))], [h], 30, simdi);
    expect(p.map((e) => e.id).toSet().length, 2);
    expect(p.first.baslik, 'Ara');
  });

  test('randevuya özel süre varsayılanı geçersiz kılar, 0 kapatır', () {
    final t = DateTime(2026, 12, 22, 10, 0);
    final ozel = r(1, t)..hatirlatDk = 1440;
    final kapali = r(2, t)..hatirlatDk = 0;
    final p = Bildirimler.plan([ozel, kapali], [], 60, simdi);
    expect(p.length, 1);
    expect(p.first.zaman, DateTime(2026, 12, 21, 10, 0));
  });

  test('en fazla 60 bildirim', () {
    final liste = [for (var i = 1; i <= 100; i++) r(i, DateTime(2026, 12, 25).add(Duration(hours: i)))];
    expect(Bildirimler.plan(liste, [], 15, simdi).length, 60);
  });

  test('etiketler', () {
    expect(Bildirimler.etiket(0), isNotEmpty);
    expect(Bildirimler.etiket(60), contains('1'));
    expect(Bildirimler.etiket(1440), contains('1'));
  });
}
