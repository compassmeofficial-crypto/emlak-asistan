import 'dart:io';

import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('port doluysa yedek porta geçer, karekod gerçek portu taşır', () async {
    final dolu = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final yedek = dolu.port + 1;
    final s = await TelSunucu.portAc([dolu.port, yedek, 0], TelSertifika.uret().sunucu());
    expect(s, isNotNull);
    expect(s!.port, isNot(dolu.port));
    final k = Uri.parse(TelSabit.karekod(anahtar: 'a' * 20, iz: 'i' * 22, ad: 'pc', adresler: ['192.168.1.5'], port: s.port));
    expect(k.queryParameters['p'], '${s.port}');
    await s.close(force: true);
    await dolu.close();
  });

  test('port verilmezse karekod varsayılan portu yazar', () {
    final k = Uri.parse(TelSabit.karekod(anahtar: 'a' * 20, iz: 'i' * 22, ad: 'pc', adresler: const []));
    expect(k.queryParameters['p'], '${TelSabit.port}');
  });
}
