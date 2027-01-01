// Kendi harita verimiz: kare doğru seçilir, 1 km dışı sayılmaz, ıssız yer ile ulaşılamayan sunucu karışmaz.
import 'package:emlak_asistan/bolge_karnesi.dart';
import 'package:emlak_asistan/harita_veri.dart';
import 'package:flutter_test/flutter_test.dart';

// tool/harita_veri.py çıktısının biçimi.
const kare = '{"e":["amenity=school","amenity=pharmacy","shop=supermarket","amenity=clinic","healthcare=clinic"],'
    '"n":[[[0],"Örnek Okulu",3703100,2742200],[[1],"Örnek Eczanesi",3703440,2743050],'
    '[[3,4],"",3703500,2743100],[[2],"",3704990,2744990]],"k":[[3700000,2730000,3700000,2760000]]}';

void main() {
  test('kare numarası dosya üreticisiyle aynı', () {
    expect(HaritaVeri.kare(37.0344, 27.4305), '740/548');
    expect(HaritaVeri.kare(37.05, 27.45), '741/549'); // tam sınır
    expect(HaritaVeri.kare(41.0082, 28.9784), '820/579');
  });

  test('çevre okunur: 1 km dışındaki market sayılmaz, deniz çizgiye ölçülür', () {
    final t = HaritaVeri.cevir(kare, 37.0344, 27.4305)!;
    final k = BolgeKarnesi.coz(t, 37.0344, 27.4305);
    expect(k.okullar.single.ad, 'Örnek Okulu');
    expect(k.ogeler['eczane']!.sayi, 1);
    expect(k.ogeler['saglik']!.sayi, 1);
    expect(k.ogeler['market']!.sayi, 0);
    expect(k.deniz, closeTo(3804, 15));
    expect(HaritaVeri.cevir('<html>', 37, 27), isNull);
  });
}
