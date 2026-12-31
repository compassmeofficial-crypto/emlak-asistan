// Programın adı kilitlidir. Bu testi değiştirmeden önce Omega'nın sohbette onayı gerekir.
import 'dart:io';

import 'package:emlak_asistan/screens/acilis_ekrani.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('programın adı: Compass Pro by Raina Kara', () {
    expect(kTamAd, 'Compass Pro by Raina Kara');
    final iss = File('tool/kurulum/compass.iss').readAsStringSync();
    expect(iss, contains('#define Ad "Compass Pro by Raina Kara"'));
    expect(iss, contains('OutputBaseFilename={#Ad}'));
    // Kurulum klasörü ve AppData adı değişmez: güncellemede kayıtlar yerinde kalsın.
    expect(iss, contains(r'DefaultDirName={autopf}\Compass Pro'));
  });
}
