import 'package:emlak_asistan/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mulk.yapili', () {
    test('daire ve işyeri yapılıdır, arsa değildir', () {
      expect(Mulk(tur: 'daire').yapili, isTrue);
      expect(Mulk(tur: 'isyeri').yapili, isTrue);
      expect(Mulk(tur: 'arsa').yapili, isFalse);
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
