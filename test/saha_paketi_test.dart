import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:emlak_asistan/cevre_analizi.dart';
import 'package:emlak_asistan/deprem.dart';
import 'package:emlak_asistan/kentsel_donusum.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/rota.dart';
import 'package:emlak_asistan/tabela.dart';
import 'package:emlak_asistan/tufe.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await L.baslat();
  });

  test('deprem dönemi bina yaşından bulunur; arsada yok', () {
    final s = DateTime(2026, 12, 21);
    expect(depremDonemi(Mulk(binaYasi: 30), simdi: s), DepremDonemi.eski); // 1996
    expect(depremDonemi(Mulk(binaYasi: 22), simdi: s), DepremDonemi.y1998); // 2004
    expect(depremDonemi(Mulk(binaYasi: 10), simdi: s), DepremDonemi.y2007); // 2016
    expect(depremDonemi(Mulk(binaYasi: 2), simdi: s), DepremDonemi.y2018); // 2024
    expect(depremDonemi(Mulk(tur: 'arsa', binaYasi: 2), simdi: s), isNull);
  });

  test('kentsel dönüşüm: alan ve pay hesabı', () {
    final r = donusumHesapla(
        arsa: 1000, emsal: 2, emsalDisiYuzde: 30, malikYuzde: 50, daireSayisi: 10, birimFiyat: 50000);
    expect(r.toplamInsaat, 2600);
    expect(r.malikPayi, 1300);
    expect(r.muteahhitPayi, 1300);
    expect(r.daireBasi, 130);
    expect(r.daireBasiDeger, 6500000);
  });

  test('rota: en erken randevudan başlayıp en yakına gider, adresliler sona', () {
    RotaDuragi d(int saat, double e, double b) =>
        RotaDuragi(Randevu(id: saat, baslangic: DateTime(2026, 12, 21, saat)), enlem: e, boylam: b);
    final a = d(9, 41.00, 29.00), uzak = d(10, 41.20, 29.20), yakin = d(11, 41.01, 29.01);
    final adresli = RotaDuragi(Randevu(id: 1, baslangic: DateTime(2026, 12, 21, 8)), adres: 'Moda, Kadıköy');
    final s = Rota.sirala([uzak, adresli, yakin, a]);
    expect(s.map((e) => e.randevu.id), [9, 11, 10, 1]);
    final u = Rota.haritaAdresi(s).toString();
    expect(u, contains('destination=Moda'));
    expect(u, contains('waypoints='));
  });

  test('TÜFE dosyası okunur, bozuk veri reddedilir', () {
    final t = Tufe.coz('{"ay":"2026-11","oran":31.13}')!;
    expect(t.ay, '2026-11');
    expect(t.oran, 31.13);
    expect(Tufe.coz('{"ay":"2026-11"}'), isNull);
    expect(Tufe.coz('bozuk'), isNull);
  });

  test('çevre: Overpass yanıtı kategorilere ayrılır, en yakın mesafe bulunur', () {
    const j = '{"elements":['
        '{"type":"node","lat":41.0005,"lon":29.0,"tags":{"amenity":"school"}},'
        '{"type":"way","center":{"lat":41.005,"lon":29.0},"tags":{"amenity":"school"}},'
        '{"type":"node","lat":41.001,"lon":29.0,"tags":{"highway":"bus_stop"}},'
        '{"type":"node","lat":41.002,"lon":29.0,"tags":{"amenity":"bench"}}]}';
    final r = CevreAnalizi.coz(j, 41.0, 29.0);
    expect(r['okul']!.sayi, 2);
    expect(r['okul']!.enYakin!.round(), closeTo(56, 2));
    expect(r['ulasim']!.sayi, 1);
    expect(r['eczane']!.sayi, 0);
  });

  test('tabela QR WhatsApp bağlantısı', () {
    final u = Tabela.whatsappAdresi('0532 111 22 33', 'Merhaba, Moda 2+1');
    expect(u, startsWith('https://wa.me/905321112233?text='));
    expect(Uri.parse(u).queryParameters['text'], 'Merhaba, Moda 2+1');
  });
}
