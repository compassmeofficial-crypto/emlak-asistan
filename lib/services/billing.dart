import '../gunluk.dart';
import '../l10n.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart' hide kIAPSource;
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

import '../magaza.dart';

import 'odeme_sunucusu.dart';

/// Google Play ya da App Store ile Pro abonelik.
///
/// App Store'da da aynı iki ürün kimliği kullanılır; satın alma kodu yerine Apple'ın imzaladığı işlem (JWS) gönderilir.
///
/// Play Console'da şu ürün kimlikleriyle iki abonelik tanımlanmalı:
/// `pro_monthly` ve `pro_yearly`. Fiyatlar koda yazılmaz, Play'den gelir.
///
/// Play'deki abonelik ödeme sunucusuna (sunucu/odeme) sorulur; sunucu Google'dan doğrular, satışı onaylar ve
/// imzalı belge döner. Pro bu belgeyle açık kalır. Sunucuya ulaşılamazsa ödeyen kullanıcı Pro'yu kaybetmez.
class BillingService extends ChangeNotifier with WidgetsBindingObserver {
  BillingService({
    required this.onProChanged,
    Map<String, String> Function()? ayar,
    Future<void> Function(String, String)? ayarYaz,
    this.sunucu = const OdemeSunucusu(),
    @visibleForTesting this.playSorgusu,
    @visibleForTesting this.saat = DateTime.now,
  })  : _ayar = ayar ?? (() => const {}),
        _ayarYaz = ayarYaz ?? ((_, __) async {});

  static const String monthlyId = 'pro_monthly';
  static const String yearlyId = 'pro_yearly';

  /// Sunucuya ulaşılamazken yeni satın alan kullanıcıya Pro bu süreyle doğrulanmadan açılır.
  static const geciciSure = Duration(days: 3);

  /// Sunucu bu kadar süre satışı onaylayamazsa uygulama kendisi onaylar (Google 3 gün sonra iade eder).
  static const kendimizOnaylaSure = Duration(hours: 24);

  static const _belgeAnahtari = 'pro_belge';
  static const _geciciAnahtari = 'pro_gecici';

  final Future<void> Function(bool) onProChanged;
  final Map<String, String> Function() _ayar;
  final Future<void> Function(String, String) _ayarYaz;
  final OdemeSunucusu sunucu;
  final DateTime Function() saat;

  /// Play'deki etkin satın alımlar; Play'e sorulamadıysa null.
  final Future<List<PurchaseDetails>?> Function()? playSorgusu;

  // Tembel: web demosunda hiç dokunulmazsa eklenti örneği oluşturulmaz.
  late final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  List<ProductDetails> products = [];
  bool available = false;
  String? error;

  /// Ödeme Play'de beklemede (ör. nakit ödeme) ya da sunucu henüz doğrulayamadı.
  bool onayBekliyor = false;

  /// iPhone: bekleyen ödeme (ör. ebeveyn onayı) sorgulanamaz, yalnızca bildirimle gelir.
  bool _appleBekleyen = false;

  /// iPhone: bu Apple hesabının ücretsiz deneme hakkı olan ürünler. Android'de Play yalnızca hakkı olana gösterir.
  Set<String> denemeHakki = const {};

  // Tanılama ekranı için; satın alma kodu yazılmaz.
  String _sonCevap = '-', _sonHata = '-', _sonUrun = '-', _sonOnay = '-';
  DateTime? _sonSorgu;
  String get tanilama => 'ödeme sunucusu: ${sunucu.kurulu ? 'kurulu' : 'kapalı'} · ürün: $_sonUrun · onay: $_sonOnay · '
      'son cevap: $_sonCevap · son hata: $_sonHata · son sorgu: ${_sonSorgu?.toIso8601String().substring(0, 19) ?? '-'}';

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    await _kayitliBelgeyeBak();
    _sub = _iap.purchaseStream.listen(
      _onPurchases,
      onError: (Object e) {
        error = _sonHata = '$e';
        notifyListeners();
      },
    );
    await _urunleriYukle();
    await esitle();
  }

  Future<void> _urunleriYukle() async {
    try {
      available = await _iap.isAvailable();
      // Doğrulama sunucusu kurulmadan satış açılmaz.
      if (available && sunucu.kurulu) {
        final r = await _iap.queryProductDetails({monthlyId, yearlyId});
        products = List<ProductDetails>.of(r.productDetails)
          ..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
        if (kApple) denemeHakki = await _appleDenemeHakki();
      }
    } catch (e) {
      error = _sonHata = '$e';
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!available || (sunucu.kurulu && products.isEmpty)) unawaited(_urunleriYukle());
    final s = _sonSorgu;
    if (onayBekliyor || s == null || saat().difference(s).abs() > const Duration(hours: 1)) unawaited(esitle());
  }

  static bool _bizim(PurchaseDetails p) => p.productID == monthlyId || p.productID == yearlyId;

  /// Parası gerçekten ödenmiş mi. Eklenti geri yüklemede askıdaki ödemeye de "restored" yazar;
  /// bu yüzden Play'in asıl durumuna bakılır.
  static bool odenmis(PurchaseDetails p) {
    if (p is GooglePlayPurchaseDetails) return p.billingClientPurchase.purchaseState == PurchaseStateWrapper.purchased;
    return p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored;
  }

  static bool _askida(PurchaseDetails p) => p is GooglePlayPurchaseDetails
      ? p.billingClientPurchase.purchaseState == PurchaseStateWrapper.pending
      : p.status == PurchaseStatus.pending;

  /// Satın alımlar arasında ödenmiş Pro abonelik var mı.
  static bool aboneVarMi(Iterable<PurchaseDetails> satinAlimlar) => satinAlimlar.any((p) => _bizim(p) && odenmis(p));

  /// Belgesi olmayan ya da süresi dolmuş Pro kapanır.
  Future<void> _kayitliBelgeyeBak() async {
    if (!sunucu.kurulu || _ayar()['pro'] != '1') return;
    if (!_belgeGecerli() && !_geciciGecerli()) await onProChanged(false);
  }

  bool _belgeGecerli() => ProBelgesi.coz(_ayar()[_belgeAnahtari] ?? '', sunucu.acikAnahtar)?.gecerli(saat()) ?? false;

  /// Geçici Pro kaydı: satın alma kodunun özeti ve ilk görüldüğü an.
  bool _geciciGecerli([String? ozet]) {
    final p = (_ayar()[_geciciAnahtari] ?? '').split('|');
    final t = p.length == 2 ? int.tryParse(p[1]) : null;
    if (t == null || (ozet != null && p[0] != ozet)) return false;
    return saat().difference(DateTime.fromMillisecondsSinceEpoch(t)).abs() < geciciSure;
  }

  Future<List<PurchaseDetails>?> _play() async {
    if (playSorgusu != null) return playSorgusu!();
    if (kApple) return _appStore();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final r = await _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases();
      if (r.error == null) return r.pastPurchases;
      _sonHata = 'Play: ${r.error!.message}';
    } catch (e) {
      _sonHata = 'Play: ${e.runtimeType}';
    }
    return null;
  }

  /// App Store'daki etkin abonelikler. Süresi biten ve iade edilenler bu listede yer almaz.
  Future<List<PurchaseDetails>?> _appStore() async {
    try {
      return [for (final t in await SK2Transaction.currentEntitlements()) appleSatisi(t)];
    } catch (e) {
      _sonHata = 'App Store: ${e.runtimeType}';
      return null;
    }
  }

  @visibleForTesting
  static PurchaseDetails appleSatisi(SK2Transaction t) => SK2PurchaseDetails(
        productID: t.productId,
        purchaseID: t.id,
        verificationData: PurchaseVerificationData(
          localVerificationData: t.jsonRepresentation ?? '',
          serverVerificationData: t.receiptData ?? '',
          source: 'app_store',
        ),
        transactionDate: t.purchaseDate,
        status: PurchaseStatus.restored,
        expirationDate: t.expirationDate,
        sk2Transaction: t,
      );

  Future<Set<String>> _appleDenemeHakki() async {
    final out = <String>{};
    for (final p in products) {
      try {
        if (await SK2Product.isIntroductoryOfferEligible(p.id)) out.add(p.id);
      } catch (_) {} // Sorulamazsa deneme yazılmaz; Apple kendi penceresinde yine gösterir.
    }
    return out;
  }

  /// Geçici Pro kaydının kimliği. Apple aynı işlemi her soruşta yeniden imzalayabilir, bu yüzden işlem numarası kullanılır.
  static String _ozet(PurchaseDetails p) => OdemeSunucusu.ozet(p is SK2PurchaseDetails
      ? 'apple:${p.sk2Transaction?.originalId ?? p.purchaseID}'
      : p.verificationData.serverVerificationData);

  Future<void>? _suren;
  bool _tekrar = false;

  /// Play'deki abonelikle Pro durumunu eşitler. Play'e ulaşılamazsa durum değişmez.
  Future<void> esitle() {
    if (_suren != null) {
      _tekrar = true;
      return _suren!;
    }
    return _suren = () async {
      try {
        do {
          _tekrar = false;
          await _esitle();
        } while (_tekrar);
      } catch (e) {
        _sonHata = '${e.runtimeType}';
      } finally {
        _suren = null;
        if (!_kapandi) notifyListeners();
      }
    }();
  }

  Future<void> _esitle() async {
    final hepsi = await _play();
    if (hepsi == null) return;
    _sonSorgu = saat();
    final odenen = [for (final p in hepsi) if (_bizim(p) && odenmis(p)) p];
    if (odenen.isNotEmpty) _appleBekleyen = false;
    var bekleyen = _appleBekleyen || hepsi.any((p) => _bizim(p) && _askida(p));
    if (!sunucu.kurulu || odenen.isEmpty) {
      onayBekliyor = bekleyen;
      if (odenen.isEmpty && (_ayar()[_belgeAnahtari] ?? '').isNotEmpty) await _ayarYaz(_belgeAnahtari, '');
      await onProChanged(odenen.isNotEmpty);
      return;
    }
    var acik = false, ulasilamadi = false;
    for (final p in odenen) {
      final kod = p.verificationData.serverVerificationData;
      final (ham, b, cevap) = await sunucu.dogrula(kod, apple: p is SK2PurchaseDetails);
      _sonUrun = p.productID;
      _sonCevap = cevap;
      Gunluk.yaz('ÖDEME ${p.productID}: sunucu $cevap');
      if (b == null) {
        ulasilamadi = true;
        _sonHata = cevap;
        await _ulasilamayanaBak(p, _ozet(p));
        continue;
      }
      _sonOnay = b.onayli ? 'verildi' : 'verilmedi';
      if (!b.acik) continue;
      acik = true;
      await _ayarYaz(_belgeAnahtari, ham!);
      if (!b.onayli) {
        bekleyen = true; // satış henüz onaylanmadı, yeniden denenecek
        await _gecikenOnay(p);
      }
    }
    if (ulasilamadi) bekleyen = true;
    onayBekliyor = bekleyen && !acik;
    if (acik) {
      if ((_ayar()[_geciciAnahtari] ?? '').isNotEmpty) await _ayarYaz(_geciciAnahtari, '');
      await onProChanged(true);
    } else if (ulasilamadi) {
      final sure = _belgeGecerli() || odenen.any((p) => _geciciGecerli(_ozet(p)));
      if (sure) onayBekliyor = false;
      await onProChanged(sure);
    } else {
      await _ayarYaz(_belgeAnahtari, '');
      await onProChanged(false);
    }
    if (bekleyen) {
      _yenidenDene();
    } else {
      _deneme = 0;
      _saat?.cancel();
    }
  }

  /// Sunucuya ulaşılamadı: ödeyen kullanıcıya geçici Pro başlar.
  Future<void> _ulasilamayanaBak(PurchaseDetails p, String ozet) async {
    if (!(_ayar()[_geciciAnahtari] ?? '').startsWith('$ozet|')) {
      await _ayarYaz(_geciciAnahtari, '$ozet|${saat().millisecondsSinceEpoch}');
    }
    await _gecikenOnay(p);
  }

  /// Satış bir gündür onaylanamadıysa iade olmasın diye uygulama onaylar.
  Future<void> _gecikenOnay(PurchaseDetails p) async {
    final t = int.tryParse(p.transactionDate ?? '');
    if (!p.pendingCompletePurchase || t == null) return;
    if (saat().difference(DateTime.fromMillisecondsSinceEpoch(t)) < kendimizOnaylaSure) return;
    try {
      await _iap.completePurchase(p);
      _sonOnay = 'uygulama gönderdi';
    } catch (e) {
      _sonOnay = 'uygulama gönderemedi (${e.runtimeType})';
    }
  }

  Timer? _saat;
  int _deneme = 0;
  bool _kapandi = false;
  static const _araliklar = [Duration(seconds: 30), Duration(minutes: 2), Duration(minutes: 10), Duration(minutes: 30)];

  void _yenidenDene() {
    _saat?.cancel();
    if (_kapandi) return;
    _saat = Timer(_araliklar[_deneme.clamp(0, _araliklar.length - 1)], esitle);
    _deneme++;
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      Gunluk.yaz('SATIN ALMA ${p.productID}: ${p.status.name}${p.error != null ? ' HATA ${p.error!.message}' : ''}');
      if (p.status == PurchaseStatus.error) error = _sonHata = p.error?.message ?? 'satın alma hatası';
    }
    if (kApple) await _appleBildirimi(list);
    // İptal cevabında da sorulur: promosyon kodu kullanılınca Play "iptal" bildirip satın almayı tanıyabiliyor.
    await esitle();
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

  /// iPhone'da işlem tamamlandı denmezse Apple her açılışta yeniden bildirir. Abonelik yine etkin listede kalır.
  Future<void> _appleBildirimi(List<PurchaseDetails> list) async {
    for (final p in list.where(_bizim)) {
      if (p.status == PurchaseStatus.pending) _appleBekleyen = true;
      if (p.status == PurchaseStatus.canceled) _appleBekleyen = false;
      if (!p.pendingCompletePurchase) continue;
      try {
        await _iap.completePurchase(p);
      } catch (e) {
        _sonHata = 'App Store: ${e.runtimeType}';
      }
    }
  }

  Future<void> restore() async {
    if (kApple) {
      try {
        // Apple hesabındaki satın almaları yeniden indirir (hesap girişi sorabilir).
        await _iap.getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>().sync();
      } catch (e) {
        _sonHata = 'App Store: ${e.runtimeType}';
      }
    }
    await esitle();
  }

  /// iPhone: Apple'ın davet kodu penceresi.
  Future<void> kodKullan() async {
    try {
      await _iap.getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>().presentCodeRedemptionSheet();
    } catch (e) {
      error = _sonHata = '$e';
      notifyListeners();
    }
  }

  /// iPhone: Apple'ın abonelik yönetme penceresi. Açılamazsa false.
  Future<bool> appleAbonelikYonet() async {
    try {
      await _iap.getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>().showManageSubscriptions();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _kapandi = true;
    _saat?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }
}
