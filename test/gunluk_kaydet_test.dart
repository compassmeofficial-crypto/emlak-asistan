import 'dart:io';

import 'package:emlak_asistan/gunluk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('günlük uzun metinle dosyaya eksiksiz yazılır', () async {
    final k = await Directory.systemTemp.createTemp('gunluk');
    final metin = List.generate(20000, (i) => '14:32:10.456 satır $i').join('\n');
    final f = await gunlukDosyayaKaydet(metin, klasor: k);
    expect(f.path, contains('CompassPro-gunluk-'));
    expect(f.path, endsWith('.txt'));
    expect(await f.readAsString(), metin);
    await k.delete(recursive: true);
  });
}
