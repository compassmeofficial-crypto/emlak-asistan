import 'dart:io';

import 'package:emlak_asistan/kfe.dart';
import 'package:flutter_test/flutter_test.dart';

const _mini = '''
{"kaynak":"TCMB EVDS","cekilme":"2026-12-18","seriler":[
{"kod":"TP.KFE.TR","ad":"Konut Fiyat Endeksi (KFE)","veri":[["2025-11",100.0],["2025-12",102.0],["2026-1",104.0],["2026-2",106.0]]},
{"kod":"TP.KFE.TR10","ad":"TR10 (İstanbul)","veri":[["2025-11",200.0],["2026-2",260.0]]}
]}
''';

void main() {
  group('KfeVeri.coz (elle yazılmış küçük örnek)', () {
    final v = KfeVeri.coz(_mini);

    test('seri sayısı ve türkiye serisi', () {
      expect(v.seriler.length, 2);
      expect(v.turkiye.kod, 'TP.KFE.TR');
      expect(v.turkiye.gorunenAd, 'Türkiye geneli');
      expect(v.seri('TP.KFE.TR10')!.gorunenAd, 'İstanbul');
    });

    test('tek haneli ay "2026-1" doğru okunur', () {
      final son = v.turkiye.noktalar.last;
      expect(son.yil, 2026);
      expect(son.ay, 2);
      expect(son.deger, 106.0);
    });

    test('değişim yüzdeleri', () {
      expect(v.turkiye.degisim(1)!, closeTo(100 * (106 / 104 - 1), 1e-9));
      expect(v.turkiye.degisim(3)!, closeTo(6.0, 1e-9));
    });

    test('yeterli geçmiş yoksa değişim null', () {
      expect(v.turkiye.degisim(12), isNull);
    });

    test('ay boşluğu olan seride değişim null (yanıltmaz)', () {
      // TR10: 2025-11 ile 2026-2 arası 3 ay, ama ara aylar eksik.
      expect(v.seri('TP.KFE.TR10')!.degisim(1), isNull);
      expect(v.seri('TP.KFE.TR10')!.degisim(3)!, closeTo(30.0, 1e-9));
    });

    test('bilinmeyen kod null döner', () {
      expect(v.seri('YOK'), isNull);
    });

    test('bozuk JSON FormatException atar', () {
      expect(() => KfeVeri.coz('{"x":1}'), throwsFormatException);
    });
  });

  group('Gerçek TCMB verisi (assets/data/kfe.json)', () {
    final v = KfeVeri.coz(File('assets/data/kfe.json').readAsStringSync());

    test('20 seri vardır: Türkiye + 19 bölge', () {
      expect(v.seriler.length, 20);
      expect(v.turkiye.kod, 'TP.KFE.TR');
    });

    test('Türkiye serisi 2010-1 ile başlar ve ay boşluğu yoktur', () {
      final n = v.turkiye.noktalar;
      expect(n.first.yil, 2010);
      expect(n.first.ay, 1);
      for (var i = 1; i < n.length; i++) {
        expect(n[i].ayNo - n[i - 1].ayNo, 1, reason: 'boşluk: ${n[i].yil}-${n[i].ay}');
      }
    });

    test('2026-11 değeri 243.92, yıllık değişim EVDS değerlerinden hesaplanır', () {
      final s = v.turkiye;
      expect(s.noktalar.last.deger, 243.92);
      final onceki = s.noktalar[s.noktalar.length - 13].deger;
      expect(s.degisim(12)!, closeTo(100 * (243.92 / onceki - 1), 1e-9));
    });

    test('tüm değerler pozitif ve sayısaldır', () {
      for (final s in v.seriler) {
        for (final n in s.noktalar) {
          expect(n.deger, greaterThan(0));
        }
      }
    });

    test('bölgeler yıllık değişime göre sıralanır', () {
      final sirali = v.bolgelerDegisimeGore(12);
      for (var i = 1; i < sirali.length; i++) {
        expect(sirali[i - 1].degisim(12)!, greaterThanOrEqualTo(sirali[i].degisim(12)!));
      }
      expect(sirali.any((s) => s.kod == 'TP.KFE.TR'), isFalse);
    });
  });

  group('il araması (bölge serileri)', () {
    final v = KfeVeri.coz(File('assets/data/kfe.json').readAsStringSync());

    test('81 ilin tamamı bir bölge serisine bağlıdır', () {
      expect(v.tumIller.length, 81);
      for (final il in v.tumIller) {
        expect(v.ilSerisi(il), isNotNull, reason: il);
      }
    });

    test('aynı bölgedeki iller aynı seriyi paylaşır; Türkçe harfsiz yazım da bulunur', () {
      expect(v.ilSerisi('Muğla')!.kod, v.ilSerisi('Aydın')!.kod);
      expect(v.ilSerisi('mugla')!.kod, 'TP.KFE.TR32');
      expect(v.ilSerisi('İstanbul')!.kod, 'TP.KFE.TR10');
      expect(v.ilSerisi('Yok Diye Bir Il'), isNull);
      expect(v.turkiye.iller, isEmpty);
    });
  });
}
