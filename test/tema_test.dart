import 'package:emlak_asistan/tema_modu.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => Renk.koyu = false);

  test('Renk getter\'ları bayrağa göre değişir', () {
    Renk.koyu = false;
    final acikZemin = Renk.zemin;
    final acikMetin = Renk.lacivert;
    Renk.koyu = true;
    expect(Renk.zemin, isNot(acikZemin));
    expect(Renk.lacivert, isNot(acikMetin));
    // Karanlıkta metin zeminden açık olmalı.
    expect(Renk.lacivert.computeLuminance(), greaterThan(Renk.zemin.computeLuminance()));
    // Dolgu üzerindeki beyaz yazı okunur kalmalı.
    expect(Renk.lacivertDolgu.computeLuminance(), lessThan(0.2));
  });

  test('tasarimTemasi parlaklığı ve bayrağı doğru bırakır', () {
    Renk.koyu = false;
    final k = tasarimTemasi(koyu: true);
    expect(k.brightness, Brightness.dark);
    expect(Renk.koyu, false); // eski değer geri yüklenir
    final a = tasarimTemasi();
    expect(a.brightness, Brightness.light);
    expect(k.scaffoldBackgroundColor, isNot(a.scaffoldBackgroundColor));
  });

  test('TemaModu varsayılanı cihaz ayarıdır', () {
    expect(TemaModu.secim, TemaSecimi.sistem);
    expect(TemaModu.themeMode, ThemeMode.system);
  });
}
