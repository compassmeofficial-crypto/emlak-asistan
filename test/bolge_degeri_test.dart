// Değer yalnızca kullanıcının aynı mahalledeki kendi mülklerinden çıkar; 5 mülk yoksa fiyat yoktur.
import 'package:emlak_asistan/bolge_degeri.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

final simdi = DateTime(2027, 1, 2);
var _id = 0;

Mulk m({double fiyat = 10000000, double m2 = 100, int yas = 5, int kat = 2, String mahalle = 'Yalıkavak', String tur = 'daire', String islem = 'satilik',
        String durum = 'aktif', double? kapanis, String manzara = '', int gun = 30}) =>
    Mulk(id: ++_id, baslik: 'Örnek $_id', il: 'Muğla', ilce: 'Bodrum', mahalle: mahalle, tur: tur, islem: islem, fiyat: fiyat, m2: m2, binaYasi: yas,
        kat: kat, toplamKat: 4, durum: durum, kapanisFiyat: kapanis, olusturma: simdi.subtract(Duration(days: gun)),
        kapanisTarih: kapanis == null ? null : simdi.subtract(Duration(days: gun)))
      ..manzara = manzara;

void main() {
  final hedef = m();

  test('4 mülkle fiyat çıkmaz, 5 mülkle çıkar ve hangi mülklere dayandığını yazar', () {
    final dort = [for (var i = 0; i < 4; i++) m()];
    final r = BolgeDegeri.hesapla(hedef, dort, simdi: simdi);
    expect(r.ok, isFalse);
    expect(r.explanation.single, allOf(contains('en az 5'), contains('Yalıkavak, Bodrum'), contains('4')));
    final t = BolgeDegeri.hesapla(hedef, [...dort, m()], simdi: simdi);
    expect(t.ok, isTrue);
    expect(t.mid, closeTo(10000000, 1));
    expect(t.explanation.first, 'Yalıkavak, Bodrum bölgesindeki 5 mülkünüz baz alınarak değerleme yapılmıştır.');
  });

  test('değerlenen mülkün kendisi, başka mahalle, başka tür, kiralık, yayından kalkan ve eski kayıt sayılmaz', () {
    final l = [hedef, for (var i = 0; i < 4; i++) m(), m(mahalle: 'Bitez'), m(tur: 'villa'), m(islem: 'kiralik'), m(durum: 'pasif'), m(gun: 800), m(fiyat: 0), m(m2: 0)];
    expect(BolgeDegeri.uygunlar(l, MulkBolgesi(hedef), haric: hedef.id, simdi: simdi), hasLength(4));
    expect(BolgeDegeri.hesapla(hedef, l, simdi: simdi).ok, isFalse);
  });

  test('mahallesi girilmemiş mülk değerlenmez', () {
    final r = BolgeDegeri.hesapla(m(mahalle: ''), [for (var i = 0; i < 9; i++) m(mahalle: '')], simdi: simdi);
    expect(r.ok, isFalse);
    expect(r.explanation.single, contains('mahallesini'));
  });

  test('kat, manzara ve yaş sonucu kullanıcının kendi fiyatlarına göre değiştirir', () {
    final l = [
      for (var i = 0; i < 4; i++) m(fiyat: 12000000, yas: 3, kat: 2, manzara: 'deniz'),
      for (var i = 0; i < 4; i++) m(fiyat: 9000000, yas: 25, kat: 0, manzara: 'yok'),
    ];
    double d(Mulk x) => BolgeDegeri.hesapla(x, l, simdi: simdi).mid;
    final iyi = d(m(yas: 3, kat: 2, manzara: 'deniz')), kotu = d(m(yas: 25, kat: 0, manzara: 'yok'));
    expect(iyi, greaterThan(11500000));
    expect(kotu, lessThan(9500000));
    expect(d(m(yas: 3, kat: 2, manzara: 'yok')), lessThan(iyi)); // yalnız manzara
    expect(d(m(yas: 3, kat: 0, manzara: 'deniz')), lessThan(iyi)); // yalnız kat
    expect(d(m(yas: 25, kat: 2, manzara: 'deniz')), lessThan(iyi)); // yalnız yaş
  });

  test('sonuç hiçbir zaman kullanıcının en ucuz ve en pahalı m² fiyatının dışına çıkmaz', () {
    final l = [for (var i = 0; i < 6; i++) m(fiyat: 9000000 + i * 500000.0, yas: i * 4, kat: i % 4)];
    final r = BolgeDegeri.hesapla(m(yas: 60, kat: 0), l, simdi: simdi);
    expect(r.mid, inInclusiveRange(9000000, 11500000));
  });

  test('fiyatlar birbirinden çok farklıysa fiyat yerine nedeni yazılır', () {
    final l = [for (final f in [3000000.0, 9000000.0, 25000000.0, 5000000.0, 40000000.0]) m(fiyat: f)];
    final r = BolgeDegeri.hesapla(hedef, l, simdi: simdi);
    expect(r.ok, isFalse);
    expect(r.mid, 0);
    expect(r.explanation.single, contains('birbirinden çok farklı'));
  });

  test('gerçekleşen fiyat ilan fiyatının yerine geçer ve kaç tane olduğu yazılır; yalnız o bugüne taşınır', () {
    final l = [for (var i = 0; i < 3; i++) m(durum: 'satildi', fiyat: 99000000, kapanis: 10000000), for (var i = 0; i < 3; i++) m()];
    final r = BolgeDegeri.hesapla(hedef, l, simdi: simdi);
    expect(r.mid, closeTo(10000000, 1));
    expect(r.explanation.join(), contains('3 gerçekleşen, 3 ilan'));
    expect(BolgeDegeri.hesapla(hedef, l, simdi: simdi, bugune: (_) => 1.1).mid, inExclusiveRange(10000000, 11000000));
  });

  test('aynı manzarada mülk yoksa bunu söyler', () {
    final l = [for (var i = 0; i < 5; i++) m(manzara: 'sehir')];
    expect(BolgeDegeri.hesapla(m(manzara: 'deniz'), l, simdi: simdi).explanation.join(), contains('manzara farkı fiyata yansımadı'));
    expect(BolgeDegeri.hesapla(m(manzara: 'sehir'), l, simdi: simdi).explanation.join(), isNot(contains('yansımadı')));
  });

  test('hızlı değerleme bölgeleri sayılarıyla listelenir', () {
    final b = BolgeDegeri.bolgeler([m(mahalle: 'Bitez'), for (var i = 0; i < 5; i++) m()], simdi: simdi);
    expect([for (final x in b) (x.$1.mahalle, x.$2)], [('Yalıkavak', 5), ('Bitez', 1)]);
  });

  test('manzara notların içinde durur, notları bozmaz, kaydedilip okununca kalır', () {
    final x = m()..notlar = 'Anahtar kapıcıda\nAidat 2.000';
    x.manzara = 'deniz';
    final y = Mulk.fromMap(x.toMap());
    expect(y.manzara, 'deniz');
    expect(y.notMetni, 'Anahtar kapıcıda\nAidat 2.000');
    y.manzara = 'sehir';
    expect(y.manzara, 'sehir');
    expect(y.notMetni, x.notMetni);
    y.manzara = '';
    expect(y.notlar, 'Anahtar kapıcıda\nAidat 2.000');
    expect(x.toMap().keys, isNot(contains('manzara'))); // yeni sütun eski cihazla eşitlemeyi bozar
  });
}
