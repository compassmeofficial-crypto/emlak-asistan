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
    test('varsayılan boş; toMap/fromMap gidiş-dönüşte korunur', () {
      expect(Mulk().fotolar, isEmpty);
      final m = Mulk(baslik: 'x', fotolar: ['a.jpg', 'b.png']);
      final geri = Mulk.fromMap(m.toMap());
      expect(geri.fotolar, ['a.jpg', 'b.png']);
    });

    test('bozuk, boş ya da eksik veri boş liste verir (eski kayıtlar bozulmaz)', () {
      for (final ham in [null, '', 'bozuk{', '{"a":1}', 5]) {
        final map = Mulk(baslik: 'x').toMap()..['fotolar'] = ham;
        expect(Mulk.fromMap(map).fotolar, isEmpty, reason: '$ham');
      }
      final eski = Mulk(baslik: 'x').toMap()..remove('fotolar');
      expect(Mulk.fromMap(eski).fotolar, isEmpty);
    });

    test('video adı kaydedilir; eski kayıtta boş gelir', () {
      expect(Mulk().video, '');
      expect(Mulk.fromMap(Mulk(baslik: 'x', video: 'v.mp4').toMap()).video, 'v.mp4');
      final eski = Mulk(baslik: 'x').toMap()..remove('video');
      expect(Mulk.fromMap(eski).video, '');
    });

    test('listedeki geçersiz öğeler atlanır', () {
      final map = Mulk(baslik: 'x').toMap()..['fotolar'] = '["a.jpg", 3, "", null, "b.jpg"]';
      expect(Mulk.fromMap(map).fotolar, ['a.jpg', 'b.jpg']);
    });
  });
}
