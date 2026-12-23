import '../gunluk.dart';
import '../l10n.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Google Play Billing ile Pro abonelik.
///
/// Play Console'da şu ürün kimlikleriyle iki abonelik tanımlanmalı:
/// `pro_monthly` ve `pro_yearly`.
///
/// Uygulama her açılışta Play'deki etkin aboneliğe bakar; iptal ya da süre bitiminde Pro kapanır.
/// Sınırlama: satın alma sunucuda doğrulanmaz (sunucumuz yok); telefonu rootlu bir kullanıcı
/// yerel Pro bayrağını değiştirebilir.
class BillingService extends ChangeNotifier {
  BillingService({required this.onProChanged});

  static const String monthlyId = 'pro_monthly';
  static const String yearlyId = 'pro_yearly';

  final Future<void> Function(bool) onProChanged;
  // Tembel: web demosunda hiç dokunulmazsa eklenti örneği oluşturulmaz.
  late final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  List<ProductDetails> products = [];
  bool available = false;
  String? error;

  Future<void> init() async {
    // Google Play ödemesi yalnızca Android'de; Windows'ta eklenti yok.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _sub = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) {
        error = '$e';
        notifyListeners();
      },
    );
    try {
      available = await _iap.isAvailable();
      if (available) {
        final r = await _iap.queryProductDetails({monthlyId, yearlyId});
        products = List<ProductDetails>.of(r.productDetails)
          ..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
        await _aboneligiEsitle();
        await _iap.restorePurchases();
      }
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  /// Play'deki etkin abonelikle Pro durumunu eşitler. Abonelik iptal edildiyse ya da
  /// süresi bittiyse Pro kapanır (eskiden bir kez açılan Pro hiç kapanmıyordu).
  /// Play'e ulaşılamazsa durum değiştirilmez; çevrimdışı kullanıcı Pro'yu kaybetmez.
  Future<void> _aboneligiEsitle() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final ek = _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final r = await ek.queryPastPurchases();
      if (r.error != null) return;
      await onProChanged(aboneVarMi(r.pastPurchases));
    } catch (_) {
      // Bilinmiyorsa dokunma.
    }
  }

  /// Satın alımlar arasında etkin (beklemede olmayan) Pro abonelik var mı.
  static bool aboneVarMi(Iterable<PurchaseDetails> satinAlimlar) => satinAlimlar.any((p) =>
      (p.productID == monthlyId || p.productID == yearlyId) &&
      p.status != PurchaseStatus.pending &&
      p.status != PurchaseStatus.error &&
      p.status != PurchaseStatus.canceled);

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      Gunluk.yaz('SATIN ALMA ${p.productID}: ${p.status.name}${p.error != null ? ' HATA ${p.error!.message}' : ''}');
      if (p.status == PurchaseStatus.purchased ||
          p.status == PurchaseStatus.restored) {
        if (p.productID == monthlyId || p.productID == yearlyId) {
          await onProChanged(true);
        }
      } else if (p.status == PurchaseStatus.error) {
        error = p.error?.message;
      }
      if (p.pendingCompletePurchase) {
        await _iap.completePurchase(p);
      }
    }
    notifyListeners();
  }

  Future<void> buy(ProductDetails product) async {
    try {
      await _iap.buyNonConsumable(
          purchaseParam: PurchaseParam(productDetails: product));
    } catch (e) {
      error = L.t('billing.baslatilamadi', {'hata': e});
      notifyListeners();
    }
  }

  Future<void> restore() => _iap.restorePurchases();

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
