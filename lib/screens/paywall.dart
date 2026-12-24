import '../l10n.dart';
import 'package:flutter/material.dart';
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
            const SizedBox(height: 18),
            if (!billing.available) ...[
              // Bilgisayarda Google Play yok: Pro telefondan ya da ofis lisansıyla gelir.
              Text(L.t('pro.masaustu_nasil'), style: TextStyle(color: Renk.soluk, height: 1.45)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x1FE9B94E),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x66E9B94E)),
                ),
                child: Row(children: [
                  const Icon(Icons.groups_rounded, color: Color(0xFFE9B94E)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(L.t('pro.coklu_bilgisayar'), style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600))),
                ]),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: () => ofisPaketiMaili(context),
                  icon: const Icon(Icons.apartment_rounded, size: 18),
                  label: Text(L.t('paywall.ofis_bize_yazin'), textAlign: TextAlign.center),
                ),
              ),
            ] else if (billing.products.isEmpty)
              Text(L.t('paywall.abonelik_urunleri_bulunamadi'),
                  style: TextStyle(color: Renk.soluk))
            else
              for (final p in billing.products)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        await billing.buy(p);
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: Text('${p.title.split(' (').first} · ${p.price}'),
                    ),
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

/// Programın Pro'su (ofis paketi) için hazır doldurulmuş e-posta. Ödeme sistemi gelince satın almaya bağlanır.
const ofisPaketiAdresi = 'compassme.official@gmail.com';
Future<void> ofisPaketiMaili(BuildContext context) {
  final s = context.read<AppState>();
  final konu = L.t('paywall.ofis_mail_konu');
  final govde = L.t('paywall.ofis_mail_govde', {'ofis': s.ofis, 'ad': s.adSoyad, 'telefon': s.telefon});
  return openUri(context,
      Uri.parse('mailto:$ofisPaketiAdresi?subject=${Uri.encodeComponent(konu)}&body=${Uri.encodeComponent(govde)}'));
}
