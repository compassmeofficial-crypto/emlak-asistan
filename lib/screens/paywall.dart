import '../l10n.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../plan.dart';
import '../services/billing.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';

/// Pro abonelik ekranı. [reason] sınır mesajını gösterir.
Future<void> showPaywall(BuildContext context, {String? reason}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Renk.zemin,
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
    builder: (ctx) => _Paywall(reason: reason),
  );
}

class _Paywall extends StatelessWidget {
  const _Paywall({this.reason});
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final billing = context.watch<BillingService>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(L.t('paywall.pro'), style: Yazi.baslik),
                const SizedBox(width: 10),
                Hap(L.t('paywall.profesyonel_plan'), ton: HapTonu.kirmizi),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              L.t('paywall.sinirlari_kaldirin_musteriye_giden'),
              style: TextStyle(color: Renk.soluk, height: 1.4),
            ),
            if (reason != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Renk.kirmiziAcik,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 18, color: Renk.kirmizi),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(reason!,
                          style: TextStyle(color: Renk.kirmizi, height: 1.35)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const _Karsilastirma(),
            const SizedBox(height: 8),
            Text(L.t('paywall.pro_kapsam'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Renk.soluk, height: 1.4)),
            const SizedBox(height: 14),
            if (!billing.available)
              Text(
                L.t('paywall.abonelik_urunleri_su_an_yuklenemed'),
                style: TextStyle(color: Renk.soluk, height: 1.4),
              )
            else if (billing.products.isEmpty)
              Text(L.t('paywall.abonelik_urunleri_bulunamadi'),
                  style: TextStyle(color: Renk.soluk))
            else
              for (final plan in AbonelikPlani.listele(billing.products))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    FilledButton(
                      onPressed: () async {
                        await billing.buy(plan.urun);
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: Text(L.t(plan.yillik ? 'paywall.plan_yillik' : 'paywall.plan_aylik',
                          {'fiyat': plan.fiyat})),
                    ),
                    if (plan.denemeMetni() != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(plan.denemeMetni()!,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Renk.soluk, height: 1.35)),
                      ),
                  ]),
                ),
            if (billing.available && billing.products.isNotEmpty)
              Center(
                child: TextButton.icon(
                  onPressed: () => _davetKoduBilgisi(context),
                  icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                  label: Text(L.t('paywall.davet_kodu_soru')),
                ),
              ),
            Center(
              child: TextButton.icon(
                onPressed: () => ofisPaketiMaili(context),
                icon: const Icon(Icons.apartment_rounded, size: 18),
                label: Text(L.t('paywall.ofis_bize_yazin'), textAlign: TextAlign.center),
              ),
            ),
            if (billing.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(billing.error!,
                    style: TextStyle(color: Renk.kirmizi)),
              ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () async {
                  await billing.restore();
                  if (context.mounted) snack(context, L.t('paywall.satin_alimlar_kontrol_ediliyor'));
                },
                child: Text(L.t('paywall.satin_alimlari_geri_yukle')),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => openUri(
                    context,
                    Uri.parse(
                        'https://play.google.com/store/account/subscriptions?package=com.compasspro.app')),
                child: Text(L.t('paywall.aboneligi_yonet')),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              L.t('paywall.abonelik_google_play_hesabinizdan_'),
              style: TextStyle(color: Renk.soluk, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ücretsiz ve Pro planı yan yana gösteren tablo.
class _Karsilastirma extends StatelessWidget {
  const _Karsilastirma();

  @override
  Widget build(BuildContext context) {
    final satirlar = planSatirlari();
    return Kart(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Renk.lacivertDolgu,
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Expanded(flex: 5, child: SizedBox()),
                Expanded(
                    flex: 4,
                    child: Text(L.t('paywall.ucretsiz'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                            fontSize: 13))),
                Expanded(
                    flex: 4,
                    child: Text(L.t('paywall.pro'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14))),
              ],
            ),
          ),
          for (var i = 0; i < satirlar.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: i.isOdd ? Renk.notrAcik.withOpacity(0.5) : Colors.transparent,
                borderRadius: i == satirlar.length - 1
                    ? const BorderRadius.vertical(bottom: Radius.circular(15))
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(satirlar[i].ozellik,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Renk.lacivert,
                            fontSize: 13)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(satirlar[i].ucretsiz,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Renk.soluk, fontSize: 13)),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(satirlar[i].pro,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Renk.kirmizi,
                            fontWeight: FontWeight.w800,
                            fontSize: 13)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Paywall'da gösterilen bir plan. Play her teklif (ör. ücretsiz deneme) için ayrı bir ürün
/// döndürür; bunlar plan başına teke indirilir, deneme teklifi varsa o seçilir. Fiyat her zaman
/// denemeden sonraki yinelenen ücrettir, deneme süresi ayrıca yazılır.
class AbonelikPlani {
  AbonelikPlani(this.urun, {required this.yillik, required this.fiyat, this.denemeSuresi});
  final ProductDetails urun;
  final bool yillik;
  final String fiyat;

  /// ISO 8601 süre (ör. P14D, P2W, P1M); deneme yoksa null.
  final String? denemeSuresi;

  static List<AbonelikPlani> listele(List<ProductDetails> urunler) {
    final out = <AbonelikPlani>[];
    for (final id in const [BillingService.monthlyId, BillingService.yearlyId]) {
      final adaylar = urunler.where((p) => p.id == id).toList();
      if (adaylar.isEmpty) continue;
      AbonelikPlani? secilen;
      for (final p in adaylar) {
        final plan = _coz(p, yillik: id == BillingService.yearlyId);
        if (secilen == null || (secilen.denemeSuresi == null && plan.denemeSuresi != null)) secilen = plan;
      }
      out.add(secilen!);
    }
    return out;
  }

  static AbonelikPlani _coz(ProductDetails p, {required bool yillik}) {
    if (p is GooglePlayProductDetails && p.subscriptionIndex != null) {
      final evreler = p.productDetails.subscriptionOfferDetails![p.subscriptionIndex!].pricingPhases;
      final ilk = evreler.first;
      return AbonelikPlani(p,
          yillik: yillik,
          fiyat: evreler.last.formattedPrice,
          denemeSuresi: evreler.length > 1 && ilk.priceAmountMicros == 0 ? ilk.billingPeriod : null);
    }
    return AbonelikPlani(p, yillik: yillik, fiyat: p.price);
  }

  /// "İlk 14 gün ücretsiz; deneme bitince ... otomatik tahsil edilir." Deneme yoksa null.
  String? denemeMetni() {
    final d = denemeSuresi;
    if (d == null) return null;
    final m = RegExp(r'^P(\d+)([DWM])$').firstMatch(d);
    if (m == null) return null;
    var n = int.parse(m.group(1)!);
    final birim = m.group(2)!;
    if (birim == 'W') n *= 7;
    return L.t(birim == 'M' ? 'paywall.deneme_ay' : 'paywall.deneme_gun', {'n': n, 'fiyat': fiyatDonemli()});
  }

  String fiyatDonemli() => L.t(yillik ? 'paywall.fiyat_yil' : 'paywall.fiyat_ay', {'fiyat': fiyat});
}

/// Davet kodu nasıl kullanılır: Google Play kodu yalnızca kendi ödeme ekranında alır.
void _davetKoduBilgisi(BuildContext context) {
  Widget adim(String no, String metin) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: Renk.lacivertAcik,
            child: Text(no, style: TextStyle(fontSize: 12, color: Renk.lacivert)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(metin, style: const TextStyle(height: 1.45))),
        ]),
      );
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Renk.yuzey,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.card_giftcard_rounded, color: Renk.lacivertOrta),
            const SizedBox(width: 8),
            Expanded(child: Text(L.t('paywall.davet_kodu_baslik'), style: Yazi.baslik)),
          ]),
          const SizedBox(height: 14),
          adim('1', L.t('paywall.davet_kodu_adim1')),
          adim('2', L.t('paywall.davet_kodu_adim2')),
          Text(L.t('paywall.davet_kodu_not'),
              style: TextStyle(fontSize: 12, color: Renk.soluk, height: 1.4)),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('yedekuyari.anladim'))),
        ]),
      ),
    ),
  );
}

/// Ofis paketi (5'ten fazla bilgisayar) için hazır doldurulmuş e-posta açar.
const ofisPaketiAdresi = 'compassme.official@gmail.com';
Future<void> ofisPaketiMaili(BuildContext context) {
  final s = context.read<AppState>();
  final konu = L.t('paywall.ofis_mail_konu');
  final govde = L.t('paywall.ofis_mail_govde', {'ofis': s.ofis, 'ad': s.adSoyad, 'telefon': s.telefon});
  return openUri(context,
      Uri.parse('mailto:$ofisPaketiAdresi?subject=${Uri.encodeComponent(konu)}&body=${Uri.encodeComponent(govde)}'));
}
