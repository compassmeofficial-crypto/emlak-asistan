import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:pointycastle/export.dart';

/// Ödeme sunucusunun adresi ve imza doğrulama anahtarı (ikisi de gizli değildir).
/// Boşken satın alma kapalıdır: ürünler gösterilmez.
const kOdemeSunucusu = 'https://compass-pro-odeme.compasspro.workers.dev';
const kOdemeAcikAnahtari =
    'BHhTasCbU6mI7DidhDiTeItij5L/5sP84KgTHG4ZNFcsTclapk8eI6IE/4p04qpF0eSeL1LgplWdqAJ7B1EZq7A=';

/// Aboneliğin bitişinden sonra internetsiz telefonda Pro bu kadar daha açık kalır.
const kInternetsizSure = Duration(days: 7);

/// Sunucunun imzaladığı doğrulama sonucu.
class ProBelgesi {
  const ProBelgesi({
    required this.acik,
    required this.durum,
    required this.urun,
    required this.bitis,
    required this.onayli,
    required this.kod,
    required this.soru,
  });
  final bool acik, onayli;

  /// Google'daki abonelik durumu (ör. ACTIVE, PENDING, EXPIRED).
  final String durum, urun;
  final DateTime bitis;

  /// Satın alma kodunun özeti (kodun kendisi saklanmaz).
  final String kod;
  final String soru;

  bool gecerli(DateTime simdi) => acik && simdi.isBefore(bitis.add(kInternetsizSure));

  /// İmzası [acikAnahtar] ile tutmayan belge için null.
  static ProBelgesi? coz(String belge, String acikAnahtar) {
    try {
      final p = belge.split('.');
      if (p.length != 2) return null;
      final govde = base64Url.decode(base64Url.normalize(p[0])), imza = base64Url.decode(base64Url.normalize(p[1]));
      if (imza.length != 64) return null;
      final egri = ECCurve_secp256r1();
      final dogrulayici = ECDSASigner(SHA256Digest())
        ..init(false, PublicKeyParameter<ECPublicKey>(ECPublicKey(egri.curve.decodePoint(base64.decode(acikAnahtar)), egri)));
      final tamam = dogrulayici.verifySignature(
          Uint8List.fromList(govde), ECSignature(_sayi(imza.sublist(0, 32)), _sayi(imza.sublist(32))));
      if (!tamam) return null;
      final j = jsonDecode(utf8.decode(govde)) as Map<String, dynamic>;
      if (j['v'] != 1) return null;
      return ProBelgesi(
        acik: j['acik'] == true,
        durum: '${j['durum']}',
        urun: '${j['urun']}',
        bitis: DateTime.fromMillisecondsSinceEpoch((j['bitis'] as num).toInt()),
        onayli: j['onayli'] == true,
        kod: '${j['kod']}',
        soru: '${j['soru']}',
      );
    } catch (_) {
      return null;
    }
  }

  static BigInt _sayi(List<int> b) => b.fold(BigInt.zero, (s, x) => (s << 8) | BigInt.from(x));
}

/// Satın alma kodunu ödeme sunucusuna sorar.
class OdemeSunucusu {
  const OdemeSunucusu({this.adres = kOdemeSunucusu, this.acikAnahtar = kOdemeAcikAnahtari});
  final String adres, acikAnahtar;
  bool get kurulu => adres.isNotEmpty && acikAnahtar.isNotEmpty;

  static String ozet(String kod) => sha256.convert(utf8.encode(kod)).toString();

  /// Dönen: (imzalı belge, çözülmüş hâli, sunucunun son cevabı). Ulaşılamazsa ya da cevap güvenilmezse belge null.
  /// [apple]: kod, Apple'ın imzaladığı App Store işlemidir.
  Future<(String?, ProBelgesi?, String)> dogrula(String kod, {bool apple = false}) async {
    final r = Random.secure();
    final soru = [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final istek = await c.postUrl(Uri.parse('$adres/dogrula')).timeout(const Duration(seconds: 15));
      istek.headers.contentType = ContentType.json;
      istek.write(jsonEncode({'kod': kod, 'soru': soru, if (apple) 'magaza': 'apple'}));
      final y = await istek.close().timeout(const Duration(seconds: 25));
      final govde = await y.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (y.statusCode != 200) return (null, null, 'HTTP ${y.statusCode}');
      final ham = (jsonDecode(govde) as Map<String, dynamic>)['belge'] as String;
      final b = ProBelgesi.coz(ham, acikAnahtar);
      if (b == null || b.soru != soru || b.kod != ozet(kod)) return (null, null, 'imza tutmadı');
      return (ham, b, b.durum);
    } catch (e) {
      // Hatanın türü yeter; metninde adres ya da kod olabilir.
      return (null, null, 'ulaşılamadı (${e.runtimeType})');
    } finally {
      c.close(force: true);
    }
  }
}
