import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/gelir_screen.dart';
import 'package:emlak_asistan/screens/plan_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tahmini komisyon: satışta oran, kirada aylık kira, taraf çarpanı', () {
    final satis = Mulk(durum: 'satildi', kapanisFiyat: 5000000);
    final kira = Mulk(islem: 'kiralik', durum: 'kiralandi', kapanisFiyat: 30000);
    expect(tahminiKomisyon(satis, oran: 2, kiraAy: 1, taraf: 1), 100000);
    expect(tahminiKomisyon(satis, oran: 2, kiraAy: 1, taraf: 2), 200000);
    expect(tahminiKomisyon(kira, oran: 2, kiraAy: 1, taraf: 2), 60000);
    expect(tahminiKomisyon(Mulk(durum: 'satildi'), oran: 2, kiraAy: 1, taraf: 1), 0);
  });

  test('takvim bağlantısı UTC saatle ve yerle oluşur', () {
    final r = Randevu(
      tur: 'gosterim',
      baslik: 'Gösterim',
      baslangic: DateTime.utc(2026, 12, 21, 10, 30),
      sureDk: 60,
      yer: 'Kadıköy',
    );
    final u = takvimBaglantisi(r);
    expect(u.host, 'calendar.google.com');
    expect(u.queryParameters['dates'], '20261221T103000Z/20261221T113000Z');
    expect(u.queryParameters['location'], 'Kadıköy');
  });
}
