// Kameradan ya da bir web sayfasından gelen eşleştirme bağlantısı, bilgileri internetteki bir sunucuya göndertemez.
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('yalnızca yerel ağ adresleri kabul edilir', () {
    for (final a in ['192.168.1.20:47600', '10.0.0.5:80', '172.16.0.1:1', '172.31.255.254:65535', '169.254.3.4:9', '127.0.0.1:47600']) {
      expect(TelSabit.yerelAdres(a), isTrue, reason: a);
    }
    for (final a in [
      '8.8.8.8:443', '172.32.0.1:1', '192.169.1.1:1', '100.64.0.1:1', '192.168.1.300:1', '192.168.1.1:0', '192.168.1.1:70000',
      '192.168.1.1', 'kotu.example:443', '192.168.1.1@kotu.example:443', '192.168.1.1:443/@kotu.example', '[::1]:443', '3232235777:80', '',
    ]) {
      expect(TelSabit.yerelAdres(a), isFalse, reason: a);
    }
  });
  test('Türkçede büyük harf', () => expect(L.buyuk('Kira ve diğer'), 'KİRA VE DİĞER'));
}
