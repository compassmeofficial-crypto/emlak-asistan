// Ücretsiz değerleme hakkı her ay yenilenir; mülk silmek hakkı geri getirmez.
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('ayda ${AppState.freeDegerleme} değerleme', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final s = AppState(await Db.open(path: inMemoryDatabasePath));
    await s.load();
    final m = Mulk(baslik: 'Daire');
    await s.saveMulk(m);
    final simdi = DateTime.now();
    final gecenAy = DateTime(simdi.year, simdi.month - 1, 15);
    Future<void> degerle([DateTime? t]) =>
        s.kaydetDegerleme(DegerlemeKaydi(mulkId: m.id, alt: 1, orta: 2, ust: 3, guven: 1, tarih: t));
    // Eski sürümün toplam sayacı ve geçen ayın kayıtları bu ayı etkilemez.
    await s.setAyar('degerleme_sayac', '5');
    for (var i = 0; i < 5; i++) {
      await s.db.insert('degerleme', DegerlemeKaydi(mulkId: m.id, alt: 1, orta: 2, ust: 3, guven: 1, tarih: gecenAy).toMap());
    }
    for (var i = 0; i < AppState.freeDegerleme; i++) {
      expect(await s.degerlemeHakkiMesaji(), isNull, reason: '${i + 1}.');
      await degerle();
    }
    expect(await s.degerlemeHakkiMesaji(), contains('${AppState.freeDegerleme}'));
    await s.deleteMulk(m.id!);
    expect(await s.degerlemeHakkiMesaji(), isNotNull);
    await s.setPro(true);
    expect(await s.degerlemeHakkiMesaji(), isNull);
  });
}
