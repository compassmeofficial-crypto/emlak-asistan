import 'package:emlak_asistan/calculators_ek.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('kredi: sıfır faizde taksit = anapara / vade', () {
    final r = CalcEk.kredi(1200000, 0, 120);
    expect(r.taksit, closeTo(10000, 0.001));
    expect(r.toplamFaiz, closeTo(0, 0.001));
  });

  test('kredi: bilinen örnek (1.000.000 ₺, aylık %3, 120 ay)', () {
    final r = CalcEk.kredi(1000000, 3, 120);
    // Standart anüite formülü: 1e6 * 0.03 / (1 - 1.03^-120) ≈ 30.889,9
    expect(r.taksit, closeTo(30889.9, 0.5));
    expect(r.toplamOdeme, closeTo(r.taksit * 120, 0.001));
    expect(r.toplamFaiz, closeTo(r.toplamOdeme - 1000000, 0.001));
  });

  test('kredi: geçersiz girişte sıfır döner', () {
    expect(CalcEk.kredi(0, 3, 12).taksit, 0);
    expect(CalcEk.kredi(100000, 3, 0).taksit, 0);
  });

  test('tapu harcı: %2 + %2 ve ek masraf', () {
    final r = CalcEk.tapu(5000000, aliciDigerMasraf: 3000);
    expect(r.aliciHarc, closeTo(100000, 0.001));
    expect(r.saticiHarc, closeTo(100000, 0.001));
    expect(r.aliciToplam, closeTo(103000, 0.001));
    expect(r.saticiToplam, closeTo(100000, 0.001));
  });

  test('alan çevirisi', () {
    expect(CalcEk.alanCevir(2.5, AlanBirimi.donum, AlanBirimi.m2), closeTo(2500, 1e-9));
    expect(CalcEk.alanCevir(20000, AlanBirimi.m2, AlanBirimi.hektar), closeTo(2, 1e-9));
    expect(CalcEk.alanCevir(5, AlanBirimi.ar, AlanBirimi.m2), closeTo(500, 1e-9));
  });

  test('net/brüt m²', () {
    expect(CalcEk.netM2(120, 15), closeTo(102, 1e-9));
    expect(CalcEk.brutM2(102, 15), closeTo(120, 1e-9));
    expect(CalcEk.brutM2(100, 100), 0);
  });

  test('birim fiyat ve pazarlık', () {
    final r = CalcEk.birimFiyat(4000000, 100, pazarlikYuzde: 5);
    expect(r.m2Fiyat, closeTo(40000, 1e-9));
    expect(r.pazarlikliFiyat, closeTo(3800000, 1e-9));
    expect(r.pazarlikliM2, closeTo(38000, 1e-9));
    expect(CalcEk.birimFiyat(1, 0).m2Fiyat, 0);
  });

  test('kira artışı', () {
    final r = CalcEk.kiraArtis(20000, 25);
    expect(r.yeniKira, closeTo(25000, 1e-9));
    expect(r.fark, closeTo(5000, 1e-9));
    expect(r.yillikFark, closeTo(60000, 1e-9));
  });

  test('oran çevirisi: yıllık %41,34 → aylık ≈ %2,93 ve geri dönüş tutarlı', () {
    final a = CalcEk.yillikdenAylik(41.34);
    expect(a, closeTo(2.925, 0.001));
    expect(CalcEk.aylikdanYillik(a), closeTo(41.34, 1e-9));
    expect(CalcEk.yillikdenAylik(0), 0);
  });
}
