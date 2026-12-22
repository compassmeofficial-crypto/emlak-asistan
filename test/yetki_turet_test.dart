import 'dart:convert';

import 'package:emlak_asistan/masaustu/ag/ag_ortak.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('eski kayıtta olmayan yeni yetkiler eski yetkiden türetilir', () {
    final y = Yetki.coz(jsonEncode({'mulk_duzenle': true, 'belgeler': false, 'gelir': true, 'disa_aktar': false}));
    expect(y[Yetki.degerleme], isTrue);
    expect(y[Yetki.kira], isTrue);
    expect(y[Yetki.sozlesme], isFalse);
    expect(y[Yetki.komisyon], isTrue);
    expect(y[Yetki.yedek], isFalse);
  });

  test('kayıtlı yeni yetki türetmeyi ezer', () {
    final y = Yetki.coz(jsonEncode({'mulk_duzenle': true, 'degerleme': false}));
    expect(y[Yetki.degerleme], isFalse);
  });

  test('roller ve tablo yetkileri', () {
    expect(Yetki.rol('danisman')[Yetki.komisyon], isFalse);
    expect(Yetki.rol('danisman')[Yetki.topluMesaj], isTrue);
    expect(Yetki.rol('asistan')[Yetki.kira], isFalse);
    expect(Yetki.rol('yonetici').values.where((v) => v).length, Yetki.hepsi.length - 1);
    expect(Yetki.gerekli('kira', 'ekle'), Yetki.kira);
    expect(Yetki.gerekli('degerleme', 'ekle'), Yetki.degerleme);
    expect(Yetki.gerekli('ag_komisyon', 'guncelle'), Yetki.komisyon);
    expect(AgSabit.esitlenen, contains('kira'));
  });
}
