import 'dart:io';

import 'package:emlak_asistan/ilce_bul.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final v = IlceVeri.coz(File('assets/data/ilce.json').readAsStringSync());

  test('il ve ilçe aranır, il önce gelir', () {
    final r = v.ara('mugla');
    expect(r.first.ilMi, isTrue);
    expect(r.first.ad, 'Muğla');
    expect(v.ara('bodr').map((e) => e.metin), contains('Bodrum, Muğla'));
    expect(v.ara('IĞDIR').first.ad, 'Iğdır');
    expect(v.ara('canakkale').first.ad, 'Çanakkale');
    expect(v.ara(''), isEmpty);
    expect(v.ara('zzzzqq'), isEmpty);
  });

  test('sonuç dikdörtgeni gerçek yeri çevreler', () {
    final b = v.ara('Bodrum').firstWhere((e) => !e.ilMi);
    expect(b.minLat < 37.0344 && 37.0344 < b.maxLat, isTrue);
    expect(b.minLon < 27.4305 && 27.4305 < b.maxLon, isTrue);
    final il = v.ara('Muğla').first;
    expect(il.minLat <= b.minLat && il.maxLat >= b.maxLat, isTrue);
    expect(v.yerler.where((e) => e.ilMi).length, 81);
  });
}
