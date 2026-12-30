import 'package:sqflite/sqflite.dart' show inMemoryDatabasePath;

import '../../app_state.dart';
import '../../db.dart';
import '../../models.dart';

/// Turda gösterilen örnek kayıtlar. Yalnızca bellekte durur: veritabanına, yedeğe, telefona ve ofisteki öteki
/// bilgisayarlara gitmez, bildirim kurmaz; tur bitince kaybolur.
Future<AppState> ornekOfis(AppState gercek) async {
  final s = AppState(await Db.open(path: inMemoryDatabasePath));
  final simdi = DateTime.now();
  DateTime saat(int s, int dk) => DateTime(simdi.year, simdi.month, simdi.day, s, dk);
  var n = 0;
  Mulk mulk(String tur, String islem, double fiyat, String ilce, double m2, int oda, double e, double b) {
    n++;
    return Mulk(
      id: n,
      baslik: '${mulkTurleri[tur] ?? tur} · $ilce',
      tur: tur,
      islem: islem,
      fiyat: fiyat,
      il: 'Muğla',
      ilce: ilce,
      m2: m2,
      oda: oda,
      toplamKat: 3,
      binaYasi: n * 2,
      enlem: e,
      boylam: b,
      sahipMusteriId: 4,
      olusturma: simdi.subtract(Duration(days: n * 9)),
    );
  }

  s
    ..ayar = {...gercek.ayar, 'asistan_tanitim': '1', 'aura_tur': '1'}
    ..mulkler = [
      mulk('daire', 'satilik', 18900000, 'Bodrum', 140, 3, 37.0344, 27.4305),
      mulk('daire', 'satilik', 12400000, 'Milas', 115, 2, 37.3164, 27.7839),
      mulk('daire', 'kiralik', 55000, 'Bodrum', 95, 2, 37.0500, 27.4000),
      mulk('isyeri', 'satilik', 24750000, 'Marmaris', 180, 0, 36.8550, 28.2742),
      mulk('arsa', 'satilik', 9600000, 'Fethiye', 620, 0, 36.6217, 29.1164),
    ]
    ..musteriler = [
      Musteri(id: 1, ad: 'Ayşe K.', telefon: '', tur: 'alici'),
      Musteri(id: 2, ad: 'Elif S.', telefon: '', tur: 'kiraci'),
      Musteri(id: 3, ad: 'Mehmet D.', telefon: '', tur: 'alici'),
      Musteri(id: 4, ad: 'Zeynep A.', telefon: '', tur: 'satici'),
    ]
    ..talepler = [
      Talep(id: 1, musteriId: 1, butceMin: 10000000, butceMax: 20000000, ilce: 'Bodrum', odaMin: 2),
      Talep(id: 2, musteriId: 2, islem: 'kiralik', butceMax: 60000, ilce: 'Bodrum'),
      Talep(id: 3, musteriId: 3, butceMax: 13000000, ilce: 'Milas'),
    ]
    ..randevular = [
      Randevu(id: 1, baslik: 'Ayşe K.', baslangic: saat(11, 30), musteriId: 1, mulkId: 1),
      Randevu(id: 2, baslik: 'Elif S.', baslangic: saat(14, 0), musteriId: 2, mulkId: 3),
      Randevu(id: 3, baslik: 'Zeynep A.', tur: 'gorusme', baslangic: saat(16, 45), musteriId: 4),
    ];
  return s;
}
