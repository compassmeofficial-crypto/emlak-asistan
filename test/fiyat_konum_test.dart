import 'package:emlak_asistan/fiyat_konum.dart';
import 'package:emlak_asistan/kfe.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

// Elle yazılmış örnek endeks: Türkiye ve İstanbul (TR10) her ay %2 artar.
KfeVeri _veri() {
  String seri(String kod, String ad, double baslangic) {
    final p = <String>[];
    var d = baslangic;
    for (var ay = 0; ay < 36; ay++) {
      final yil = 2024 + ay ~/ 12;
      final a = ay % 12 + 1;
      p.add('["$yil-$a",${d.toStringAsFixed(4)}]');
      d *= 1.02;
    }
    return '{"kod":"$kod","ad":"$ad","veri":[${p.join(',')}]}';
  }

  return KfeVeri.coz('{"kaynak":"TCMB EVDS","cekilme":"2026-12-18","seriler":['
      '${seri('TP.KFE.TR', 'Konut Fiyat Endeksi (KFE)', 100)},'
      '${seri('TP.KFE.TR10', 'TR10 (İstanbul)', 100)},'
      '${seri('TP.KFE.TR32', 'TR32 (Aydın, Denizli, Muğla)', 100)}]}');
}

final _simdi = DateTime(2026, 12, 15); // endeksteki son ay: 2026-12

Mulk _satilan(int id, double m2, double kapanis, DateTime tarih,
        {String il = 'İstanbul', String ilce = 'Kadıköy', String tur = 'daire'}) =>
    Mulk(id: id, tur: tur, il: il, ilce: ilce, m2: m2, fiyat: kapanis, durum: 'satildi',
        kapanisFiyat: kapanis, kapanisTarih: tarih);

void main() {
  final v = _veri();

  group('bölge eşleme', () {
    test('il adı bölge serisine eşlenir (büyük/küçük harf ve İ duyarsız)', () {
      expect(v.bolgeSerisi('İstanbul')!.kod, 'TP.KFE.TR10');
      expect(v.bolgeSerisi('istanbul')!.kod, 'TP.KFE.TR10');
      expect(v.bolgeSerisi('Muğla')!.kod, 'TP.KFE.TR32');
    });
    test('bilinmeyen il null döner', () {
      expect(v.bolgeSerisi('Atlantis'), isNull);
      expect(v.bolgeSerisi(''), isNull);
    });
    test('ay değeri tam ay eşleşmesiyle okunur', () {
      expect(v.turkiye.degerAy(2024, 1), 100.0);
      expect(v.turkiye.degerAy(2023, 12), isNull);
    });
  });

  group('fiyat konumu', () {
    // 5 emsal: hepsi 2025-12'de (endeks 100*1.02^23) 100 m², 5.000.000 TL kapandı.
    // Bugünkü endeks 1.02^35. Düzeltme çarpanı = 1.02^12.
    final carpan = 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02 * 1.02;
    List<Mulk> emsaller() => [
          for (var i = 0; i < 5; i++)
            _satilan(10 + i, 100, 5000000, DateTime(2025, 12, 5)),
        ];

    test('emsal tutarları endeksle bugüne taşınır', () {
      final m = Mulk(id: 1, il: 'İstanbul', ilce: 'Kadıköy', m2: 100, fiyat: 5000000 * carpan);
      final k = hesapla(m, emsaller(), v, simdi: _simdi);
      expect(k.seviye, KonumSeviye.civar);
      expect(k.medyanBirim!, closeTo(50000 * carpan, 1));
      expect(k.sapma!.abs(), lessThan(0.001));
      expect(k.endeksliDuzeltme, isTrue);
      expect(k.emsalSayisi, 5);
    });

    test('düzeltme olmasaydı aynı ilan pahalı görünürdü (düzeltmenin etkisi)', () {
      final m = Mulk(id: 1, il: 'İstanbul', ilce: 'Kadıköy', m2: 100, fiyat: 5000000 * carpan);
      // İlanın birim fiyatı, endekslenmemiş (eski) emsal birim fiyatıyla kıyaslanırsa:
      final duzeltmesiz = m.fiyat / m.m2 / 50000 - 1;
      expect(duzeltmesiz, greaterThan(0.2));
    });

    test('seviyeler sapmaya göre', () {
      Mulk ilan(double oran) =>
          Mulk(id: 1, il: 'İstanbul', ilce: 'Kadıköy', m2: 100, fiyat: 5000000 * carpan * oran);
      expect(hesapla(ilan(0.80), emsaller(), v, simdi: _simdi).seviye, KonumSeviye.dusuk);
      expect(hesapla(ilan(0.90), emsaller(), v, simdi: _simdi).seviye, KonumSeviye.alt);
      expect(hesapla(ilan(1.00), emsaller(), v, simdi: _simdi).seviye, KonumSeviye.civar);
      expect(hesapla(ilan(1.10), emsaller(), v, simdi: _simdi).seviye, KonumSeviye.ust);
      expect(hesapla(ilan(1.30), emsaller(), v, simdi: _simdi).seviye, KonumSeviye.yuksek);
    });

    test('aynı mahallede 3 emsal varsa yalnızca onlar kullanılır', () {
      Mulk mah(int id, String mahalle, double kapanis) => Mulk(
          id: id, il: 'İstanbul', ilce: 'Kadıköy', mahalle: mahalle, m2: 100,
          fiyat: kapanis, durum: 'satildi', kapanisFiyat: kapanis,
          kapanisTarih: DateTime(2025, 12, 5));
      final havuz = [
        for (var i = 0; i < 3; i++) mah(60 + i, 'Moda', 5000000),
        for (var i = 0; i < 5; i++) mah(70 + i, 'Göztepe', 9000000),
      ];
      final m = Mulk(id: 1, il: 'İstanbul', ilce: 'Kadıköy', mahalle: 'Moda', m2: 100, fiyat: 5000000 * carpan);
      final k = hesapla(m, havuz, v, simdi: _simdi);
      expect(k.emsalSayisi, 3);
      expect(k.medyanBirim!, closeTo(50000 * carpan, 1));
    });

    test('3\'ten az emsalde seviye yok, neden yazılır', () {
      final m = Mulk(id: 1, il: 'İstanbul', m2: 100, fiyat: 5000000);
      final k = hesapla(m, emsaller().take(2).toList(), v, simdi: _simdi);
      expect(k.seviye, isNull);
      expect(k.neden, contains('3'));
      expect(k.emsalSayisi, 2);
    });

    test('kendisi, başka il, başka tür ve çok farklı m² emsal sayılmaz', () {
      final m = Mulk(id: 1, il: 'İstanbul', m2: 100, fiyat: 5000000);
      final havuz = [
        m,
        _satilan(20, 100, 5e6, DateTime(2025, 12, 5), il: 'Ankara'),
        _satilan(21, 100, 5e6, DateTime(2025, 12, 5), tur: 'arsa'),
        _satilan(22, 400, 5e6, DateTime(2025, 12, 5)),
      ];
      expect(hesapla(m, havuz, v, simdi: _simdi).emsalSayisi, 0);
    });

    test('3 yıldan eski emsal kullanılmaz', () {
      final m = Mulk(id: 1, il: 'İstanbul', m2: 100, fiyat: 5000000);
      final eski = [for (var i = 0; i < 5; i++) _satilan(30 + i, 100, 5e6, DateTime(2023, 1, 5))];
      expect(hesapla(m, eski, v, simdi: _simdi).emsalSayisi, 0);
    });

    test('arsa için endeks düzeltmesi yapılmaz ve bu belirtilir', () {
      final m = Mulk(id: 1, tur: 'arsa', il: 'Muğla', m2: 500, fiyat: 5e6);
      final havuz = [
        for (var i = 0; i < 4; i++)
          _satilan(40 + i, 500, 5e6, DateTime(2026, 6, 1), il: 'Muğla', tur: 'arsa')
      ];
      final k = hesapla(m, havuz, v, simdi: _simdi);
      expect(k.endeksliDuzeltme, isFalse);
      expect(k.medyanBirim, 10000);
      expect(k.seviye, KonumSeviye.civar);
    });

    test('arsada 1 yıldan eski emsal kullanılmaz (düzeltme yok)', () {
      final m = Mulk(id: 1, tur: 'arsa', il: 'Muğla', m2: 500, fiyat: 5e6);
      final havuz = [
        for (var i = 0; i < 4; i++)
          _satilan(50 + i, 500, 5e6, DateTime(2025, 1, 1), il: 'Muğla', tur: 'arsa')
      ];
      expect(hesapla(m, havuz, v, simdi: _simdi).emsalSayisi, 0);
    });

    test('m² veya fiyat yoksa neden döner', () {
      final k = hesapla(Mulk(id: 1, il: 'İstanbul'), const [], v, simdi: _simdi);
      expect(k.seviye, isNull);
      expect(k.neden, isNotNull);
    });

    test('bölge trendi: bölge ve Türkiye yıllık değişimi', () {
      final m = Mulk(id: 1, il: 'İstanbul', m2: 100, fiyat: 5e6);
      final k = hesapla(m, const [], v, simdi: _simdi);
      expect(k.bolgeBulundu, isTrue);
      expect(k.bolgeYillik!, closeTo(100 * (carpan - 1), 1e-3));
      expect(k.turkiyeYillik!, closeTo(100 * (carpan - 1), 1e-3));
    });

    test('il serisi bulunamazsa Türkiye serisine düşer ve bildirir', () {
      final m = Mulk(id: 1, il: 'Atlantis', m2: 100, fiyat: 5e6);
      final k = hesapla(m, const [], v, simdi: _simdi);
      expect(k.bolgeBulundu, isFalse);
      expect(k.bolgeAdi, 'Türkiye geneli');
    });
  });
}
