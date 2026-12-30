// Prim: her danışman hizmet verdiği tarafın bedelinden, yöneticiyle anlaştığı oranda alır.
import 'package:emlak_asistan/masaustu/ag/ag_ortak.dart';
import 'package:emlak_asistan/masaustu/ag/prim.dart';
import 'package:flutter_test/flutter_test.dart';

Prim _p({
  String alici = 'a',
  String satici = 's',
  double ab = 2,
  double sb = 2,
  PrimOrani ao = const PrimOrani(40),
  PrimOrani so = const PrimOrani(50),
}) => Prim(alici: alici, satici: satici, aliciBedel: ab, saticiBedel: sb, aliciOran: ao, saticiOran: so);

void main() {
  test('10 milyonluk satış: alıcının danışmanı %40, satıcınınki %50', () {
    final h = _p().hesapla(10000000, kira: false);
    expect(h.aliciBedel, 200000);
    expect(h.saticiBedel, 200000);
    expect(h.aliciPrim, 80000);
    expect(h.saticiPrim, 100000);
    expect(h.toplam, 400000);
    expect(h.ofis, 220000);
  });

  test('iki tarafa aynı danışman baktıysa prim ikisinin toplamından', () {
    final h = _p(satici: 'a', so: const PrimOrani(40)).hesapla(10000000, kira: false);
    expect(h.aliciPrim + h.saticiPrim, 160000);
  });

  test('hizmet bedeli değiştirilebilir, danışmansız taraf ofise kalır', () {
    final h = _p(satici: '', ab: 1.5).hesapla(10000000, kira: false);
    expect(h.aliciPrim, 60000);
    expect(h.saticiPrim, 0);
    expect(h.ofis, 290000);
  });

  test('bindelik satış fiyatından alınır, aynı danışmana bir kez yazılır', () {
    const b = PrimOrani(5, binde: true);
    final ayri = _p(ao: b).hesapla(10000000, kira: false);
    expect(ayri.aliciPrim, 50000);
    expect(ayri.saticiPrim, 100000);
    final tek = _p(satici: 'a', ao: b, so: b);
    expect(tek.tekBindelik, isTrue);
    final h = tek.hesapla(10000000, kira: false);
    expect(h.aliciPrim + h.saticiPrim, 50000);
  });

  test('kiralamada bedel aylık kira üzerinden', () {
    final h = _p(ab: 1, sb: 0).hesapla(30000, kira: true);
    expect(h.toplam, 30000);
    expect(h.aliciPrim, 12000);
  });

  test('sonradan indirim: yüzdelik prim aynı oranda düşer, bindelik düşmez', () {
    final h = _p(so: const PrimOrani(5, binde: true)).hesapla(10000000, kira: false, tutar: 300000);
    expect(h.aliciPrim, 60000);
    expect(h.saticiPrim, 50000);
    expect(h.ofis, 190000);
    expect(_p(ab: 0, sb: 0).hesapla(10000000, kira: false, tutar: 100).ofis, 100);
  });

  test('satıra yazılıp okununca aynı kalır', () {
    final r = _p(ao: const PrimOrani(5, binde: true)).satir(7);
    expect(r['id'], 7);
    expect(Prim.satirdan(r).satir(7), r);
  });

  test('yetkisiz danışman ötekinin oranını görmez, ilgisiz kaydı hiç almaz', () {
    final r = _p().satir(7);
    final a = Prim.satirdan(Prim.suz(r, 'a')!);
    expect(a.aliciOran.oran, 40);
    expect(a.saticiOran.oran, 0);
    expect(Prim.suz(r, 'baska'), isNull);
    expect(r['satici_oran'], 50);
  });

  test('prim kaydı komisyon yetkisi ister', () {
    expect(Yetki.gerekli('ag_prim', 'guncelle'), Yetki.komisyon);
    expect(AgSabit.esitlenen, containsAll(['ag_prim', 'ag_prim_oran']));
  });
}
