import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  fotoTestleri();
  group('Mulk.yapili', () {
    test('daire ve işyeri yapılıdır, arsa değildir', () {
      expect(Mulk(tur: 'daire').yapili, isTrue);
      expect(Mulk(tur: 'isyeri').yapili, isTrue);
      expect(Mulk(tur: 'arsa').yapili, isFalse);
    });

    test('yeni türler: müstakil, villa, otel, depo yapılı; tarla değil', () {
      for (final t in ['mustakil', 'villa', 'otel', 'depo']) {
        expect(Mulk(tur: t).yapili, isTrue, reason: t);
      }
      expect(Mulk(tur: 'tarla').yapili, isFalse);
    });

    test('anaTur: veri gruplarına bağlanır ve her tür bir ada sahiptir', () {
      expect(anaTur('villa'), 'daire');
      expect(anaTur('mustakil'), 'daire');
      expect(anaTur('otel'), 'isyeri');
      expect(anaTur('depo'), 'isyeri');
      expect(anaTur('tarla'), 'arsa');
      expect(anaTur('arsa'), 'arsa');
      for (final k in mulkTurleri.keys) {
        expect(const ['daire', 'isyeri', 'arsa'], contains(anaTur(k)), reason: k);
      }
    });
  });

  group('Mulk.olcuMetni', () {
    test('daire: m² ve oda', () {
      expect(Mulk(tur: 'daire', m2: 120, oda: 3).olcuMetni, '120 m² · 3 oda');
    });
    test('arsa: yalnızca m², "0 oda" yazılmaz', () {
      final t = Mulk(tur: 'arsa', m2: 500, oda: 0).olcuMetni;
      expect(t, '500 m²');
      expect(t, isNot(contains('oda')));
    });
    test('arsada oda değeri girilmiş olsa bile yazılmaz', () {
      expect(Mulk(tur: 'arsa', m2: 500, oda: 3).olcuMetni, '500 m²');
    });
    test('oda 0 olan işyerinde oda yazılmaz', () {
      expect(Mulk(tur: 'isyeri', m2: 80, oda: 0).olcuMetni, '80 m²');
    });
    test('m² ondalıksa yuvarlanır', () {
      expect(Mulk(tur: 'arsa', m2: 499.6).olcuMetni, '500 m²');
    });
  });
}

void fotoTestleri() {
  group('Mulk.fotolar', () {
    test('varsayılan boş; toMap/fromMap gidiş-dönüşte ad ve kategori korunur', () {
      expect(Mulk().fotolar, isEmpty);
      final m = Mulk(baslik: 'x', fotolar: [const MedyaKaydi('a.jpg', 'ic'), const MedyaKaydi('b.png', 'genel')]);
      final geri = Mulk.fromMap(m.toMap());
      expect([for (final f in geri.fotolar) '${f.ad}:${f.tur}'], ['a.jpg:ic', 'b.png:genel']);
    });

    test('eski kayıt (yalnızca dosya adları) "genel" olarak okunur', () {
      final map = Mulk(baslik: 'x').toMap()..['fotolar'] = '["a.jpg","b.jpg"]';
      final l = Mulk.fromMap(map).fotolar;
      expect([for (final f in l) '${f.ad}:${f.tur}'], ['a.jpg:genel', 'b.jpg:genel']);
    });

    test('bozuk, boş ya da eksik veri boş liste verir (eski kayıtlar bozulmaz)', () {
      for (final ham in [null, '', 'bozuk{', '{"a":1}', 5]) {
        final map = Mulk(baslik: 'x').toMap()..['fotolar'] = ham;
        expect(Mulk.fromMap(map).fotolar, isEmpty, reason: '$ham');
      }
      final eski = Mulk(baslik: 'x').toMap()..remove('fotolar');
      expect(Mulk.fromMap(eski).fotolar, isEmpty);
    });

    test('videolar adı ve türüyle kaydedilir; eski kayıtta boş gelir', () {
      expect(Mulk().videolar, isEmpty);
      final m = Mulk(baslik: 'x', videolar: [const MedyaKaydi('a.mp4', 'ic'), const MedyaKaydi('b.mp4', 'dis')]);
      final geri = Mulk.fromMap(m.toMap());
      expect([for (final v in geri.videolar) '${v.ad}:${v.tur}'], ['a.mp4:ic', 'b.mp4:dis']);
      final eski = Mulk(baslik: 'x').toMap()..remove('videolar');
      expect(Mulk.fromMap(eski).videolar, isEmpty);
    });

    test('bozuk video verisi boş liste verir; bilinmeyen tür genel sayılır', () {
      for (final ham in [null, '', 'bozuk{', '{"a":1}', 7, '[{"x":1}]', '[1, 2]']) {
        final map = Mulk(baslik: 'x').toMap()..['videolar'] = ham;
        expect(Mulk.fromMap(map).videolar, isEmpty, reason: '$ham');
      }
      final map = Mulk(baslik: 'x').toMap()..['videolar'] = '[{"ad":"a.mp4","tur":"garip"}]';
      expect(Mulk.fromMap(map).videolar.single.tur, 'genel');
    });

    test('listedeki geçersiz öğeler atlanır', () {
      final map = Mulk(baslik: 'x').toMap()..['fotolar'] = '["a.jpg", 3, "", null, "b.jpg"]';
      expect([for (final f in Mulk.fromMap(map).fotolar) f.ad], ['a.jpg', 'b.jpg']);
    });
  });
}
