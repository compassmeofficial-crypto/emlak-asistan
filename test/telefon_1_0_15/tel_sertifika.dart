// Yayındaki telefon sürümünden (surum-1.0.15) olduğu gibi alındı; yalnız testte kullanılır, değiştirilmez.
// ignore_for_file: type=lint
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' hide Digest;

/// Telefon-bilgisayar bağlantısının TLS kimliği. Bilgisayar kendi sertifikasını bir kez üretir;
/// karekod sertifikanın izini taşır, telefon yalnızca izi tutan bilgisayarla konuşur.
class TelSertifika {
  TelSertifika(this.sertifika, this.ozelAnahtar);

  /// PEM metinleri.
  final String sertifika, ozelAnahtar;

  String get iz => izi(base64.decode(sertifika.split('\n').where((s) => !s.startsWith('-----')).join()));

  /// Sertifikanın SHA-256 özetinin ilk 128 biti (karekod küçük kalsın diye kısaltılır).
  static String izi(List<int> der) => base64Url.encode(sha256.convert(der).bytes.sublist(0, 16)).replaceAll('=', '');

  SecurityContext sunucu() => SecurityContext(withTrustedRoots: false)
    ..useCertificateChainBytes(ascii.encode(sertifika))
    ..usePrivateKeyBytes(ascii.encode(ozelAnahtar));

  /// Yalnızca sertifikasının izi [iz] olan bilgisayara bağlanan istemci. İz boşsa hiçbir yere bağlanmaz.
  static HttpClient istemci(String iz) =>
      HttpClient(context: SecurityContext(withTrustedRoots: false))
        ..findProxy = ((_) => 'DIRECT')
        ..badCertificateCallback = ((c, _, _) => iz.isNotEmpty && izi(c.der) == iz);

  /// [adres]teki (ip:port) bilgisayarın sertifika izini okur; hiçbir veri göndermez. Ulaşılamazsa null.
  static Future<String?> izAl(String adres) async {
    final u = Uri.tryParse('https://$adres');
    if (u == null || u.host.isEmpty) return null;
    String? iz;
    try {
      final s = await SecureSocket.connect(
        u.host,
        u.port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (c) {
          iz = izi(c.der);
          return true;
        },
        timeout: const Duration(seconds: 4),
      );
      s.destroy();
      return iz;
    } catch (_) {
      return null;
    }
  }

  /// İzin ilk 80 biti, iki ekranda gözle karşılaştırılacak biçimde (ör. 7K2M-QX9D-4TRV-W3HB).
  static String kod(String iz) {
    const harf = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    final b = base64Url.decode(base64Url.normalize(iz));
    var v = BigInt.zero;
    for (final x in b.take(10)) {
      v = (v << 8) | BigInt.from(x);
    }
    final s = [for (var i = 15; i >= 0; i--) harf[((v >> (5 * i)) & BigInt.from(31)).toInt()]].join();
    return [for (var i = 0; i < 16; i += 4) s.substring(i, i + 4)].join('-');
  }

  /// Yeni P-256 anahtarı ve kendinden imzalı sertifika.
  static TelSertifika uret() {
    final r = Random.secure();
    Uint8List rastgele(int n) => Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
    final rnd = FortunaRandom()..seed(KeyParameter(rastgele(32)));
    final p256 = ECCurve_secp256r1();
    final cift = (ECKeyGenerator()..init(ParametersWithRandom(ECKeyGeneratorParameters(p256), rnd))).generateKeyPair();
    final ozel = cift.privateKey, acik = cift.publicKey;

    const ecAcik = [6, 7, 0x2a, 0x86, 0x48, 0xce, 0x3d, 2, 1];
    const egri = [6, 8, 0x2a, 0x86, 0x48, 0xce, 0x3d, 3, 1, 7];
    final imzaTuru = _der(0x30, [6, 8, 0x2a, 0x86, 0x48, 0xce, 0x3d, 4, 3, 2]);
    final ad = _der(0x30, _der(0x31, _der(0x30, [6, 3, 0x55, 4, 3, ..._der(0x0c, ascii.encode('Compass Pro'))])));
    final govde = _der(0x30, [
      ..._sayi(BigInt.parse(rastgele(15).map((b) => b.toRadixString(16).padLeft(2, '0')).join(), radix: 16) + BigInt.one),
      ...imzaTuru,
      ...ad,
      // Süreye bakılmaz (güven yalnızca izden gelir); geniş tutulur.
      ..._der(0x30, [..._der(0x17, ascii.encode('200101000000Z')), ..._der(0x18, ascii.encode('21000101000000Z'))]),
      ...ad,
      ..._der(0x30, [
        ..._der(0x30, [...ecAcik, ...egri]),
        ..._der(3, [0, ...acik.Q!.getEncoded(false)]),
      ]),
    ]);
    final imzaci = Signer('SHA-256/ECDSA')..init(true, ParametersWithRandom(PrivateKeyParameter<ECPrivateKey>(ozel), rnd));
    final imza = imzaci.generateSignature(govde) as ECSignature;
    final sertifika = _der(0x30, [
      ...govde,
      ...imzaTuru,
      ..._der(3, [0, ..._der(0x30, [..._sayi(imza.r), ..._sayi(imza.s)])]),
    ]);
    final gizli = _baytlar(ozel.d!);
    final pkcs8 = _der(0x30, [
      ..._sayi(BigInt.zero),
      ..._der(0x30, [...ecAcik, ...egri]),
      ..._der(4, _der(0x30, [..._sayi(BigInt.one), ..._der(4, [...List.filled(32 - gizli.length, 0), ...gizli])])),
    ]);
    return TelSertifika(_pem('CERTIFICATE', sertifika), _pem('PRIVATE KEY', pkcs8));
  }

  static Uint8List _der(int tur, List<int> icerik) {
    final n = icerik.length;
    return Uint8List.fromList([tur, if (n < 128) n else if (n < 256) ...[0x81, n] else ...[0x82, n >> 8, n & 255], ...icerik]);
  }

  static List<int> _baytlar(BigInt v) {
    final h = v.toRadixString(16);
    final c = h.length.isOdd ? '0$h' : h;
    return [for (var i = 0; i < c.length; i += 2) int.parse(c.substring(i, i + 2), radix: 16)];
  }

  static Uint8List _sayi(BigInt v) {
    final b = _baytlar(v);
    return _der(2, [if (b.first > 127) 0, ...b]);
  }

  static String _pem(String ad, List<int> der) {
    final b = base64.encode(der);
    return [
      '-----BEGIN $ad-----',
      for (var i = 0; i < b.length; i += 64) b.substring(i, min(i + 64, b.length)),
      '-----END $ad-----',
      '',
    ].join('\n');
  }
}
