// Arazi ve çevre karelerinin okunması: rakım farkları toplanır, alanın içi 0 sayılır, uzak olan yazılmaz.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:emlak_asistan/yer_bilgisi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const e = 37.0344, b = 27.4305;
  // Hücre: satır (37.0344 * 1200) % 60 = 41, sütun (27.4305 * 1200) % 60 = 36
  List<int> arazi(int gorus) {
    final p = Uint8List(6 * 3600);
    const s = 41 * 60;
    void fark(int x, int v) {
      p[s + x] = v & 255;
      p[3600 + s + x] = (v >> 8) & 255;
    }

    fark(0, 300);
    fark(20, -215);
    fark(37, 999); // sağdaki hücre sonucu etkilemez
    p[2 * 3600 + s + 36] = 12;
    p[3 * 3600 + s + 36] = gorus;
    return gzip.encode(p);
  }

  // 0,2 derecelik kare: satır 37.0344 * 1200 % 240 = 41, sütun 27.4305 * 1200 % 240 = 36
  List<int> deniz(int kat2, int kat5) {
    final p = Uint8List(2 * 240 * 240);
    p[41 * 240 + 36] = kat2;
    p[240 * 240 + 41 * 240 + 36] = kat5;
    return gzip.encode(p);
  }

  final cevre = utf8.encode(jsonEncode({
    'mahalle': [
      ['Komşu Mahallesi', 3710000, 2743000, 3710000, 2744000, 3711000, 2744000, 3710000, 2743000],
      ['Örnek Mahallesi', 3703000, 2742000, 3703000, 2744000, 3704000, 2744000, 3704000, 2742000, 3703000, 2742000],
    ],
    'anayol': [
      ['D330', 3703540, 2742000, 3703540, 2744000],
    ],
    'sanayi': [
      [3703400, 2743000, 3703400, 2743100, 3703500, 2743100, 3703500, 2743000, 3703400, 2743000],
    ],
    'mezarlik': [
      [3704000, 2743000, 3704000, 2743100, 3704100, 2743100, 3704000, 2743000],
    ],
    'koruma': [
      [3703450, 2743060, 3703450, 2743100, 3703500, 2743100, 3703450, 2743060],
    ],
  }));

  test('mahalle, arazi ve dikkat edilecekler okunur', () {
    final y = YerBilgisi.coz(arazi(20), cevre, e, b, deniz: deniz(9, 23));
    expect(y.mahalle, 'Örnek Mahallesi');
    expect(y.rakim, 85);
    expect(y.egim, 12);
    expect((y.manzara, y.manzara5), ('orta', 'yuksek'));
    // Koruma alanı yakında ama nokta içinde değil; mezarlık 663 m uzakta.
    expect(y.dikkat.map((d) => d.$1), ['sanayi', 'anayol']);
    expect(y.dikkat.first.$2, 0);
    expect(y.dikkat.last.$2, closeTo(111, 1));
  });

  test('manzara basamakları; deniz üstünde arazi yazılmaz; bozuk ya da eksik veri çökertmez', () {
    expect([0, 8, 9, 22, 23, 40].map((g) => YerBilgisi.coz(arazi(72), null, e, b, deniz: deniz(g, 0)).manzara),
        ['yok', 'az', 'orta', 'orta', 'yuksek', 'yuksek']);
    final kara = YerBilgisi.coz(arazi(72), null, e, b, deniz: const []);
    expect((kara.manzara, kara.manzara5), ('yok', 'yok'), reason: 'karesi yoksa deniz görünmüyor');
    expect(YerBilgisi.coz(arazi(72), null, e, b).manzara, isNull, reason: 'inmediyse bir şey söylenmez');
    final su = YerBilgisi.coz(arazi(255), null, e, b, deniz: deniz(40, 40));
    expect(su.rakim, isNull);
    expect(su.manzara, isNull);
    expect(YerBilgisi.coz([1, 2, 3], [4, 5], e, b).bos, isTrue);
    expect(YerBilgisi.coz(null, null, e, b).bos, isTrue);
  });
}
