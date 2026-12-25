// Satın alma: askıda, ödendi, iptal, iade, süresi dolmuş, internetsiz, sunucu kapalı, sahte cevap, geri yükleme.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:emlak_asistan/services/billing.dart';
import 'package:emlak_asistan/services/odeme_sunucusu.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:pointycastle/export.dart';

const kod = 'uydurma-satin-alma-kodu';
final egri = ECCurve_secp256r1();

(ECPrivateKey, String) anahtarUret(int tohum) {
  final r = Random(tohum);
  final f = FortunaRandom()..seed(KeyParameter(Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)))));
  final k = (ECKeyGenerator()..init(ParametersWithRandom(ECKeyGeneratorParameters(egri), f))).generateKeyPair();
  return (k.privateKey, base64.encode(k.publicKey.Q!.getEncoded(false)));
}

String belge(ECPrivateKey k, Map<String, Object?> v) {
  String u(List<int> b) => base64Url.encode(b).replaceAll('=', '');
  final g = utf8.encode(jsonEncode(v));
  final i = (ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))..init(true, PrivateKeyParameter<ECPrivateKey>(k)))
      .generateSignature(Uint8List.fromList(g)) as ECSignature;
  List<int> b32(BigInt n) => [for (var x = 31; x >= 0; x--) ((n >> (8 * x)) & BigInt.from(255)).toInt()];
  return '${u(g)}.${u([...b32(i.r), ...b32(i.s)])}';
}

class SahteMagaza extends InAppPurchasePlatform {
  final akis = StreamController<List<PurchaseDetails>>.broadcast();
  int onay = 0;
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => akis.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> k) async => ProductDetailsResponse(
      productDetails: [ProductDetails(id: k.first, title: '', description: '', price: '₺1', rawPrice: 1, currencyCode: 'TRY')],
      notFoundIDs: const []);
  @override
  Future<void> completePurchase(PurchaseDetails p) async => onay++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final (gizli, acikAnahtar) = anahtarUret(1);
  late HttpServer http;
  late int port;
  late SahteMagaza magaza;
  late Map<String, String> ayar;
  late DateTime simdi;
  late List<PurchaseDetails>? play;
  late int istek, httpKodu;
  late Map<String, Object?> cevap;
  late ECPrivateKey imzalayan;
  Map<String, Object?> Function(Map<String, Object?>)? boz;
  BillingService? b;

  PurchaseDetails satis({PurchaseStateWrapper durum = PurchaseStateWrapper.purchased, bool onayli = false, Duration once = Duration.zero}) =>
      GooglePlayPurchaseDetails.fromPurchase(PurchaseWrapper(
        orderId: '',
        packageName: 'p',
        purchaseTime: simdi.subtract(once).millisecondsSinceEpoch,
        purchaseToken: kod,
        signature: '',
        products: const ['pro_monthly'],
        isAutoRenewing: true,
        originalJson: '{}',
        isAcknowledged: onayli,
        purchaseState: durum,
      )).first;

  setUp(() async {
    HttpOverrides.global = null;
    // Eklentinin gerçek Android kanalına bağlanmasını önler.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    InAppPurchase.instance;
    debugDefaultTargetPlatformOverride = null;
    InAppPurchasePlatform.instance = magaza = SahteMagaza();
    ayar = {};
    simdi = DateTime(2027, 1, 10, 12);
    play = [];
    istek = 0;
    httpKodu = 200;
    imzalayan = gizli;
    boz = null;
    cevap = {'acik': true, 'durum': 'ACTIVE', 'onayli': true, 'bitis': DateTime(2027, 2, 10).millisecondsSinceEpoch};
    http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = http.port;
    http.listen((r) async {
      istek++;
      final g = jsonDecode(await utf8.decodeStream(r)) as Map<String, dynamic>;
      r.response.statusCode = httpKodu;
      var v = <String, Object?>{'v': 1, 'urun': 'pro_monthly', ...cevap, 'kod': OdemeSunucusu.ozet(g['kod'] as String), 'soru': g['soru']};
      if (boz != null) v = boz!(v);
      r.response.write(jsonEncode({'belge': belge(imzalayan, v)}));
      await r.response.close();
    });
  });
  tearDown(() async {
    b?.dispose();
    b = null;
    await http.close(force: true);
  });

  Future<BillingService> ac({bool kurulu = true}) async {
    b?.dispose();
    b = null;
    b = BillingService(
      onProChanged: (v) async => ayar['pro'] = v ? '1' : '0',
      ayar: () => ayar,
      ayarYaz: (k, v) async => ayar[k] = v,
      sunucu: kurulu ? OdemeSunucusu(adres: 'http://127.0.0.1:$port', acikAnahtar: acikAnahtar) : const OdemeSunucusu(adres: '', acikAnahtar: ''),
      playSorgusu: () async => play,
      saat: () => simdi,
    );
    await b!.init();
    return b!;
  }

  bool pro() => ayar['pro'] == '1';
  Future<void> sunucuyuKapat() async => http.close(force: true);

  test('ödenmiş abonelik doğrulanınca Pro açılır; satışı sunucu onaylar', () async {
    play = [satis()];
    final s = await ac();
    expect(pro(), isTrue);
    expect(s.onayBekliyor, isFalse);
    expect(magaza.onay, 0);
    expect(s.products, isNotEmpty);
  });

  test('24. bulgu: askıdaki ödeme açılışta, bildirimde ve geri yüklemede Pro açmaz', () async {
    play = [satis(durum: PurchaseStateWrapper.pending)];
    final s = await ac();
    expect(pro(), isFalse);
    expect(s.onayBekliyor, isTrue);
    // Eklenti geri yüklemede askıdaki ödemeye "restored" yazar.
    play!.first.status = PurchaseStatus.restored;
    await s.restore();
    magaza.akis.add(play!);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(pro(), isFalse);
    expect(istek, 0);
    // Ödeme tamamlanınca açılır.
    play = [satis()];
    await s.esitle();
    expect(pro(), isTrue);
    expect(s.onayBekliyor, isFalse);
  });

  test('uygulama açıkken satın alınca Pro açılır; "iptal" cevabında da Play yeniden sorulur (promosyon kodu)', () async {
    await ac();
    expect(pro(), isFalse);
    play = [satis()];
    magaza.akis.add([satis()..status = PurchaseStatus.canceled]);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(pro(), isTrue);
  });

  test('yenilemesi iptal edilen abonelik süresi bitene kadar açık, bitince ve iadede kapanır', () async {
    play = [satis(onayli: true)];
    cevap = {...cevap, 'durum': 'CANCELED'};
    final s = await ac();
    expect(pro(), isTrue);
    play = []; // süre bitti ya da iade edildi: Play artık listelemiyor
    await s.esitle();
    expect(pro(), isFalse);
    expect(ayar['pro_belge'], '');
  });

  test('Play listelese de sunucu "kapalı" derse Pro kapanır (süresi dolmuş, bekletilen ödeme)', () async {
    play = [satis(onayli: true)];
    final s = await ac();
    for (final d in ['EXPIRED', 'ON_HOLD', 'GECERSIZ']) {
      ayar['pro'] = '1';
      cevap = {'acik': false, 'durum': d, 'onayli': false, 'bitis': 0};
      await s.esitle();
      expect(pro(), isFalse, reason: d);
    }
  });

  test('internetsiz: Pro bitişten 7 gün sonrasına kadar açık kalır, sonra kapanır', () async {
    play = [satis(onayli: true)];
    await ac();
    await sunucuyuKapat();
    play = null; // Play'e de ulaşılamıyor
    simdi = DateTime(2027, 2, 16);
    await ac();
    expect(pro(), isTrue);
    simdi = DateTime(2027, 2, 18);
    await ac();
    expect(pro(), isFalse);
  });

  test('sunucu kapalıyken eski abone Pro kaybetmez', () async {
    play = [satis(onayli: true)];
    await ac();
    httpKodu = 503;
    simdi = DateTime(2027, 2, 1);
    final s = await ac();
    expect(pro(), isTrue);
    expect(s.onayBekliyor, isFalse);
  });

  test('sunucu kapalıyken yeni ödeyen geçici Pro alır, 3 günden uzun sürmez, sunucu gelince kalıcı olur', () async {
    httpKodu = 503;
    play = [satis()];
    await ac();
    expect(pro(), isTrue);
    expect(magaza.onay, 0);
    simdi = simdi.add(const Duration(days: 2));
    await ac();
    expect(pro(), isTrue);
    simdi = simdi.add(const Duration(days: 2));
    final s = await ac();
    expect(pro(), isFalse);
    expect(s.onayBekliyor, isTrue);
    httpKodu = 200;
    await s.esitle();
    expect(pro(), isTrue);
    expect(ayar['pro_gecici'], '');
  });

  test('satış bir gün onaylanamazsa uygulama onaylar (iade olmasın)', () async {
    httpKodu = 503;
    play = [satis(once: const Duration(hours: 23))];
    await ac();
    expect(magaza.onay, 0);
    play = [satis(once: const Duration(hours: 25))];
    await ac();
    expect(magaza.onay, 1);
    // Sunucu Pro'yu doğruladı ama onayı veremedi.
    httpKodu = 200;
    cevap = {...cevap, 'onayli': false};
    await ac();
    expect(magaza.onay, 2);
    expect(pro(), isTrue);
  });

  test('sahte cevap: başka anahtarla imza, başka satışın belgesi, eski cevabın tekrarı kabul edilmez', () async {
    play = [satis()];
    for (final (ad, hazirla) in <(String, void Function())>[
      ('imza', () => imzalayan = anahtarUret(2).$1),
      ('kod', () => boz = (v) => {...v, 'kod': 'x'}),
      ('tekrar', () => boz = (v) => {...v, 'soru': '0' * 32}),
    ]) {
      imzalayan = gizli;
      boz = null;
      ayar.clear();
      hazirla();
      final s = await ac();
      expect(ayar['pro_belge'], isNull, reason: ad);
      expect(s.tanilama, contains('imza tutmadı'), reason: ad);
    }
  });

  test('elle açılmış Pro (belgesiz ya da oynanmış belge) kapanır', () async {
    play = null;
    ayar = {'pro': '1'};
    await ac();
    expect(pro(), isFalse);
    final sahte = belge(anahtarUret(3).$1, {'v': 1, 'acik': true, 'durum': 'ACTIVE', 'urun': 'pro_monthly', 'onayli': true, 'bitis': DateTime(2030).millisecondsSinceEpoch, 'kod': '', 'soru': ''});
    ayar = {'pro': '1', 'pro_belge': sahte};
    await ac();
    expect(pro(), isFalse);
  });

  test('aylıktan yıllığa geçişte açık olan satış yeter', () async {
    play = [satis(onayli: true), satis(durum: PurchaseStateWrapper.pending)];
    final s = await ac();
    expect(pro(), isTrue);
    expect(s.onayBekliyor, isFalse);
  });

  test('sunucu kurulmadan satış kapalı: ürün gösterilmez', () async {
    final s = await ac(kurulu: false);
    expect(s.available, isTrue);
    expect(s.products, isEmpty);
    expect(const OdemeSunucusu().kurulu, kOdemeSunucusu.isNotEmpty);
  });

  test('tanılama satın alma kodunu göstermez', () async {
    play = [satis()];
    final s = await ac();
    expect(s.tanilama, allOf(contains('pro_monthly'), contains('verildi'), contains('ACTIVE')));
    expect(s.tanilama, isNot(contains(kod)));
    expect(ayar.values.join(), isNot(contains(kod)));
  });
}
