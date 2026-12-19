import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

/// Google Play Billing ile Pro abonelik.
///
/// Play Console'da şu ürün kimlikleriyle iki abonelik tanımlanmalı:
/// `pro_monthly` ve `pro_yearly`.
///
/// Sınırlama: satın alma sunucuda doğrulanmaz ve iptal/süre bitimi izlenmez.
/// Üretime çıkmadan önce sunucu tarafı doğrulama eklenmelidir.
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
        await _iap.restorePurchases();
      }
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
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
      error = 'Satın alma başlatılamadı: $e';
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
