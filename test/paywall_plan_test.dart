import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/screens/paywall.dart';
import 'package:emlak_asistan/services/billing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

PricingPhaseWrapper _evre(String donem, int mikro, String fiyat) => PricingPhaseWrapper(
    billingCycleCount: 1,
    billingPeriod: donem,
    formattedPrice: fiyat,
    priceAmountMicros: mikro,
    priceCurrencyCode: 'TRY',
    recurrenceMode: RecurrenceMode.infiniteRecurring);

List<GooglePlayProductDetails> _urun(String id, String donem, String fiyat, {bool deneme = false}) =>
    GooglePlayProductDetails.fromProductDetails(ProductDetailsWrapper(
      description: '',
      name: 'Pro',
      productId: id,
      productType: ProductType.subs,
      title: 'Pro (Compass Pro)',
      subscriptionOfferDetails: [
        SubscriptionOfferDetailsWrapper(
            basePlanId: 'temel', offerTags: const [], offerIdToken: 't1', pricingPhases: [_evre(donem, 1, fiyat)]),
        if (deneme)
          SubscriptionOfferDetailsWrapper(
              basePlanId: 'temel',
              offerId: 'deneme',
              offerTags: const [],
              offerIdToken: 't2',
              pricingPhases: [_evre('P2W', 0, 'Ücretsiz'), _evre(donem, 1, fiyat)]),
      ],
    ));

void main() {
  setUpAll(() => L.sinamaDosyadan('tr'));

  test('deneme teklifi planı teke indirir, fiyat yinelenen ücrettir', () {
    final urunler = [
      ..._urun(BillingService.yearlyId, 'P1Y', '₺1.999,99', deneme: true),
      ..._urun(BillingService.monthlyId, 'P1M', '₺299,99', deneme: true),
    ];
    expect(urunler.length, 4); // Play her teklif için ayrı ürün döndürür.
    final planlar = AbonelikPlani.listele(urunler);
    expect(planlar.length, 2);
    expect(planlar.first.yillik, false);
    expect(planlar.first.fiyat, '₺299,99');
    expect(planlar.first.denemeMetni(), contains('İlk 14 gün ücretsiz'));
    expect(planlar.first.denemeMetni(), contains('ayda ₺299,99'));
    expect(planlar.last.fiyat, '₺1.999,99');
    expect((planlar.last.urun as GooglePlayProductDetails).offerToken, 't2');
  });

  test('deneme yoksa deneme metni gösterilmez', () {
    final planlar = AbonelikPlani.listele(_urun(BillingService.monthlyId, 'P1M', '₺299,99'));
    expect(planlar.single.denemeMetni(), isNull);
    expect(planlar.single.fiyat, '₺299,99');
  });
}
