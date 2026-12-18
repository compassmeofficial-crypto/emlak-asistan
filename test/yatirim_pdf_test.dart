import 'dart:io';

import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/services/yatirim_pdf.dart';
import 'package:emlak_asistan/yatirim.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('yatırım sunumu PDF üretilir ve önizleme dosyasına yazılır', () async {
    await initializeDateFormatting('tr_TR');
    final mulk = Mulk(
      baslik: 'Moda deniz manzaralı 3+1',
      tur: 'daire',
      il: 'İstanbul',
      ilce: 'Kadıköy',
      mahalle: 'Caferağa',
      m2: 120,
      oda: 3,
      kat: 4,
      toplamKat: 8,
      binaYasi: 5,
      asansor: true,
      otopark: true,
      fiyat: 5250000,
      notlar: 'Ferah, ebeveyn banyolu, deniz manzaralı.',
      enlem: 40.9877,
      boylam: 29.0260,
    );
    Mulk satilan(double kapanis, double lat) => Mulk(
          tur: 'daire', islem: 'satilik', durum: 'satildi', m2: 120,
          fiyat: kapanis, kapanisFiyat: kapanis,
          kapanisTarih: DateTime(2026, 10, 1), enlem: lat, boylam: 29.026,
        );
    final konum = FiyatKonumu.hesapla(
        mulk, [satilan(4800000, 40.988), satilan(4900000, 40.989), satilan(5000000, 40.986)],
        now: DateTime(2026, 12, 18));
    const girdi = YatirimGirdi(
        alisFiyati: 5250000, aylikKira: 28000, aylikGider: 2500, alisMasrafiYuzde: 2, yil: 5);
    final b = await YatirimPdf.bytes(
      mulk: mulk,
      girdi: girdi,
      senaryolar: const [
        Senaryo('Temkinli', degerArtisYuzde: 5, kiraArtisYuzde: 10),
        Senaryo('Beklenen', degerArtisYuzde: 10, kiraArtisYuzde: 15),
        Senaryo('İyimser', degerArtisYuzde: 15, kiraArtisYuzde: 20),
      ],
      konum: konum,
      danisman: 'Ayşe Kaya',
      ofis: 'Kaya Emlak',
      telefon: '0532 111 22 33',
      tarih: DateTime(2026, 12, 18),
      imza: true,
    );
    expect(String.fromCharCodes(b.take(5)), '%PDF-');
    expect(b.length, greaterThan(10000));
    final dir = Directory('build/onizleme')..createSync(recursive: true);
    File('${dir.path}/yatirim.pdf').writeAsBytesSync(b);
  });
}
