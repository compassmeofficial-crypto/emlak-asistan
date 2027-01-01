// iPhone'a özel davranışlar: App Store satışı, metinler, deneme teklifi, bildirim ve paylaşım yeri.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/bildirim.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/magaza.dart';
import 'package:emlak_asistan/screens/paywall.dart';
import 'package:emlak_asistan/services/billing.dart';
import 'package:emlak_asistan/services/odeme_sunucusu.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

import 'odeme_test.dart' show anahtarUret, belge;

class _Magaza extends InAppPurchasePlatform {
  final akis = StreamController<List<PurchaseDetails>>.broadcast();
  final tamamlanan = <String?>[];
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => akis.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> k) async =>
      ProductDetailsResponse(productDetails: const [], notFoundIDs: const []);
  @override
  Future<void> completePurchase(PurchaseDetails p) async => tamamlanan.add(p.purchaseID);
}

SK2Transaction islem({String jws = 'a.b.c', String id = '2', String ilk = '1'}) => SK2Transaction(
    id: id, originalId: ilk, productId: 'pro_monthly', purchaseDate: '1', appAccountToken: null, receiptData: jws);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final (gizli, acik) = anahtarUret(7);
  setUpAll(() => L.sinamaDosyadan('tr'));
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('iPhone metinlerinde Google Play geçmez, Android metni değişmez (20 dil)', () {
    const anahtarlar = ['paywall.abonelik_google_play_hesabinizdan_', 'paywall.abonelik_urunleri_su_an_yuklenemed', 'yedekuyari.ilk_metin'];
    for (final d in kDiller) {
      L.sinamaDosyadan(d.kod);
      for (final a in anahtarlar) {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final ios = L.t(a);
        expect(ios.contains('Google'), isFalse, reason: '${d.kod} $a');
        expect(ios.contains('{'), isFalse);
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        expect(L.t(a), isNot(ios), reason: '${d.kod} $a');
      }
      expect(L.t(anahtarlar[0]).contains('Google Play'), isTrue);
    }
    L.sinamaDosyadan('tr');
  });

  test('bildirim ve paylaşım iPhone\'da kullanılabilir', () {
    expect(Bildirimler.desteklenir, isTrue);
    expect(paylasimYeri().isEmpty, isFalse);
  });

  test('ücretsiz deneme yalnızca hakkı olana yazılır', () {
    final u = AppStoreProduct2Details.fromSK2Product(SK2Product(
      id: 'pro_monthly',
      displayName: 'Pro',
      displayPrice: '₺249,00',
      description: '',
      price: 249,
      type: SK2ProductType.autoRenewable,
      subscription: SK2SubscriptionInfo(
        subscriptionGroupID: 'g',
        subscriptionPeriod: const SK2SubscriptionPeriod(value: 1, unit: SK2SubscriptionPeriodUnit.month),
        promotionalOffers: [
          SK2SubscriptionOffer(
            price: 0,
            type: SK2SubscriptionOfferType.introductory,
            period: const SK2SubscriptionPeriod(value: 2, unit: SK2SubscriptionPeriodUnit.week),
            periodCount: 1,
            paymentMode: SK2SubscriptionOfferPaymentMode.freeTrial,
          ),
        ],
      ),
      priceLocale: SK2PriceLocale(currencyCode: 'TRY', currencySymbol: '₺'),
    ));
    expect(AbonelikPlani.listele([u]).single.denemeSuresi, isNull);
    final p = AbonelikPlani.listele([u], denemeHakki: {'pro_monthly'}).single;
    expect(p.denemeSuresi, 'P2W');
    expect(p.fiyat, '₺249,00');
    expect(p.denemeMetni(), contains('14'));
  });

  group('satın alma', () {
    late HttpServer http;
    late _Magaza magaza;
    late Map<String, String> ayar;
    late List<PurchaseDetails>? etkin;
    late List<Map<String, dynamic>> istekler;
    late bool sunucuAcik;
    BillingService? b;
    final simdi = DateTime(2027, 2, 1);

    setUp(() async {
      HttpOverrides.global = null;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      InAppPurchase.instance;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      InAppPurchasePlatform.instance = magaza = _Magaza();
      ayar = {};
      istekler = [];
      sunucuAcik = true;
      etkin = [];
      http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      http.listen((r) async {
        final g = jsonDecode(await utf8.decodeStream(r)) as Map<String, dynamic>;
        istekler.add(g);
        if (!sunucuAcik) {
          r.response.statusCode = 503;
        } else {
          r.response.write(jsonEncode({
            'belge': belge(gizli, {
              'v': 1, 'urun': 'pro_monthly', 'acik': true, 'durum': 'ACTIVE', 'onayli': true,
              'bitis': DateTime(2027, 3, 1).millisecondsSinceEpoch,
              'kod': OdemeSunucusu.ozet(g['kod'] as String), 'soru': g['soru'],
            })
          }));
        }
        await r.response.close();
      });
    });
    tearDown(() async {
      b?.dispose();
      await http.close(force: true);
    });
    Future<BillingService> ac() async {
      b = BillingService(
        onProChanged: (v) async => ayar['pro'] = v ? '1' : '0',
        ayar: () => ayar,
        ayarYaz: (k, v) async => ayar[k] = v,
        sunucu: OdemeSunucusu(adres: 'http://127.0.0.1:${http.port}', acikAnahtar: acik),
        playSorgusu: () async => etkin,
        saat: () => simdi,
      );
      await b!.init();
      return b!;
    }

    test('etkin abonelik sunucuda Apple işlemi olarak doğrulanır, Pro açılır', () async {
      etkin = [BillingService.appleSatisi(islem())];
      final s = await ac();
      expect(ayar['pro'], '1');
      expect(s.onayBekliyor, isFalse);
      expect(istekler.single['magaza'], 'apple');
      expect(istekler.single['kod'], 'a.b.c');
    });

    test('yeni satış Apple\'a tamamlandı diye bildirilir; ebeveyn onayı beklerken Pro açılmaz', () async {
      final s = await ac();
      PurchaseDetails olay(PurchaseStatus d) => SK2PurchaseDetails(
          productID: 'pro_monthly', purchaseID: d == PurchaseStatus.pending ? null : '2', transactionDate: '1', status: d,
          verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: 'a.b.c', source: 'app_store'));
      magaza.akis.add([olay(PurchaseStatus.pending)]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect((s.onayBekliyor, ayar['pro'], magaza.tamamlanan.length), (true, '0', 0));
      etkin = [BillingService.appleSatisi(islem())];
      magaza.akis.add([olay(PurchaseStatus.purchased)]);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((s.onayBekliyor, ayar['pro']), (false, '1'));
      expect(magaza.tamamlanan, ['2']);
    });

    test('sunucu yanıt vermezse geçici Pro; yeniden imzalanan aynı abonelik süreyi baştan başlatmaz', () async {
      sunucuAcik = false;
      etkin = [BillingService.appleSatisi(islem())];
      final s = await ac();
      expect(ayar['pro'], '1');
      final ilk = ayar['pro_gecici'];
      etkin = [BillingService.appleSatisi(islem(jws: 'x.y.z', id: '3'))];
      await s.esitle();
      expect(ayar['pro_gecici'], ilk);
    });

    test('abonelik bitince (listede yok) Pro kapanır; App Store sorulamazsa durum değişmez', () async {
      ayar['pro'] = '1';
      etkin = [BillingService.appleSatisi(islem())];
      final s = await ac();
      expect(ayar['pro'], '1');
      etkin = null;
      await s.esitle();
      expect(ayar['pro'], '1');
      etkin = [];
      await s.esitle();
      expect(ayar['pro'], '0');
    });
  });
}
