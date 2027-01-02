import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:emlak_asistan/acilis_saati_ffi.dart';
import 'package:emlak_asistan/masaustu/asistan/web_motor.dart';
import 'package:emlak_asistan/masaustu/drive/kasa.dart';
import 'package:emlak_asistan/masaustu/drive/mac_zincir.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mac tarayıcısı: betik sonucu Map olarak gelir, yazı bozulmaz', () {
    expect(betikSonucu(jsonEncode({'metin': 'Ağaçlı\nköşk', 'no': '12'})), {'metin': 'Ağaçlı\nköşk', 'no': '12'});
    expect(betikSonucu('"ilan"'), 'ilan');
    expect(betikSonucu('düz yazı'), 'düz yazı');
    expect(betikSonucu(5), 5);
  });

  test('Mac tarayıcısı: belge indirilir, sayfa açılır', () {
    expect(belgeAdresi(Uri.parse('https://a.com/Tapu%20Belgesi.PDF?x=1')), isTrue);
    expect(belgeAdresi(Uri.parse('https://a.com/ilan/123')), isFalse);
    expect(belgeAdresi(Uri.parse('file:///a.pdf')), isFalse);
  });

  test('Drive izni şifrelenir, yanlış anahtarla açılmaz', () {
    final a = Uint8List.fromList(List.generate(32, (i) => i)), n = Uint8List(12), s = utf8.encode('izin-ğüş');
    final k = MacZincir.sifre(true, a, n, s);
    expect(utf8.decode(MacZincir.sifre(false, a, n, k)), 'izin-ğüş');
    expect(utf8.decode(k, allowMalformed: true).contains('izin'), isFalse);
    expect(() => MacZincir.sifre(false, Uint8List(32), n, k), throwsA(anything));
  });

  test('gerçek Mac: Anahtar Zinciri ve açılış saati', () {
    final k = Kasa.kapat('örnek');
    expect(utf8.decode(base64Decode(k), allowMalformed: true).contains('örnek'), isFalse);
    expect(Kasa.ac(k), 'örnek');
    expect(acilistanBeriSaniye(), greaterThan(0));
  }, skip: !Platform.isMacOS);
}
