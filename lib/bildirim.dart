import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import 'gunluk.dart';
import 'l10n.dart';
import 'kira.dart';
import 'models.dart';
import 'magaza.dart';

/// Zamanlanacak tek bir bildirim.
class PlanliBildirim {
  const PlanliBildirim(this.id, this.zaman, this.baslik, this.govde);
  final int id;
  final DateTime zaman;
  final String baslik, govde;
}

/// Randevu ve hatırlatıcı bildirimleri. Telefonda yerel zamanlanır, sunucu gerekmez.
/// Kullanıcı randevudan ne kadar önce haber almak istediğini seçer; 0 = kapalı.
class Bildirimler {
  /// Seçenekler dakika cinsindendir.
  static const secenekler = <int>[0, 15, 30, 60, 120, 1440];
  static const varsayilanDk = 60;
  // Ses kanala bağlıdır ve sonradan değişmez; ses değişince kanal kimliği de değişir.
  static const _kanal = 'randevu_v2';
  static const _eskiKanallar = ['randevu_v1'];
  static const _hatirlaticiIdBas = 1000000;
  static const _yetkiIdBas = 2000000;
  static const _eslesmeIdBas = 3000000;
  static const _fiyatIdBas = 4000000;
  static const _tahsilIdBas = 5000000;
  static const _geriBildirimIdBas = 6000000;
  static const _kiraIdBas = 7000000;
  static const _kiraGecikmeIdBas = 7500000;

  /// Kira ödeme gününden kaç gün sonra gecikme hatırlatması gelir.
  static const kiraGecikmeGun = 3;

  /// Yetki bitişinden kaç gün önce, saat kaçta haber verilir.
  static const yetkiOnceGun = 7;
  static const yetkiSaat = 10;
  static const _enFazla = 60;

  static final _eklenti = FlutterLocalNotificationsPlugin();
  static bool _hazir = false;

  static bool get desteklenir => !kIsWeb && (kApple || defaultTargetPlatform == TargetPlatform.android);

  static IOSFlutterLocalNotificationsPlugin? get _ios =>
      _eklenti.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  /// Seçenek etiketi: Kapalı, 15 dk, 1 saat, 1 gün.
  static String etiket(int dk) {
    if (dk <= 0) return L.t('hatirlatici.kapali');
    if (dk >= 1440) return L.t('hatirlatici.gun', {'n': dk ~/ 1440});
    if (dk >= 60) return L.t('hatirlatici.saat', {'n': dk ~/ 60});
    return L.t('hatirlatici.dk', {'n': dk});
  }

  static Future<void> baslat() async {
    if (!desteklenir || _hazir) return;
    try {
      await _eklenti.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_bildirim'),
        // İzin açılışta değil, ilk randevuda sorulur.
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestSoundPermission: false, requestBadgePermission: false),
      ));
      _hazir = true;
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      for (final k in _eskiKanallar) {
        await android?.deleteNotificationChannel(k);
      }
    } catch (e) {
      debugPrint('Bildirim başlatılamadı: $e');
    }
  }

  /// Bildirim iznini ister (Android 13+). İzin varsa true döner.
  static Future<bool> izinIste() async {
    if (!desteklenir) return false;
    try {
      await baslat();
      if (kApple) return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('Bildirim izni sorulamadı: $e');
      return false;
    }
  }

  /// Tam dakika bildirim izni ("Alarmlar ve hatırlatıcılar"). Yoksa ayar sayfasını açar.
  /// Verilmezse bildirimler yine kurulur, yalnızca Android birkaç dakika kaydırabilir.
  static Future<void> tamZamanIzniIste() async {
    if (!desteklenir) return;
    try {
      await baslat();
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null && await android.canScheduleExactNotifications() != true) {
        await android.requestExactAlarmsPermission();
      }
    } catch (e) {
      debugPrint('Tam zaman izni sorulamadı: $e');
    }
  }

  static Future<bool> izinVar() async {
    if (!desteklenir) return false;
    try {
      await baslat();
      if (kApple) return (await _ios?.checkPermissions())?.isEnabled ?? false;
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Yaklaşan randevu ve hatırlatıcılardan zamanlanacak bildirimleri çıkarır (saf hesap, test edilebilir).
  /// Randevular [onceDk] dakika önce haber verir; hatırlatıcılar kendi saatinde çalar.
  static List<PlanliBildirim> plan(
    List<Randevu> randevular,
    List<Hatirlatici> hatirlaticilar,
    int onceDk,
    DateTime simdi, {
    List<Mulk> mulkler = const [],
    List<Kira> kiralar = const [],
  }) {
    final saat = DateFormat.Hm(L.intlYerel);
    final out = <PlanliBildirim>[];
    {
      for (final r in randevular) {
        if (r.id == null || r.yapildi) continue;
        final dk = r.hatirlatDk ?? onceDk;
        if (dk <= 0) continue;
        final zaman = r.baslangic.subtract(Duration(minutes: dk));
        if (!zaman.isAfter(simdi)) continue;
        final yer = r.yer.trim();
        final govde = L.t('bildirim.saat_gosterim', {'saat': saat.format(r.baslangic)}) +
            (yer.isEmpty ? '' : ' · $yer');
        out.add(PlanliBildirim(r.id!, zaman, r.gorunenBaslik, govde));
      }
    }
    for (final h in hatirlaticilar) {
      if (h.id == null || h.yapildi || !h.zaman.isAfter(simdi)) continue;
      final metin = h.metin.trim();
      out.add(PlanliBildirim(
        _hatirlaticiIdBas + h.id!,
        h.zaman,
        metin.isEmpty ? L.t('bildirim.baslik') : metin,
        L.t('bildirim.saat_gosterim', {'saat': saat.format(h.zaman)}),
      ));
    }
    // Yetki bitişi: kapanmamış mülkte bitişten 7 gün önce sabah haber verilir.
    for (final m in mulkler) {
      final b = m.yetkiBitis;
      if (m.id == null || b == null || m.kapandi) continue;
      final g = b.subtract(const Duration(days: yetkiOnceGun));
      final zaman = DateTime(g.year, g.month, g.day, yetkiSaat);
      if (!zaman.isAfter(simdi)) continue;
      out.add(PlanliBildirim(
        _yetkiIdBas + m.id!,
        zaman,
        L.t('bildirim_ek.yetki_baslik'),
        L.t('bildirim_ek.yetki_metin', {'baslik': m.baslik, 'n': yetkiOnceGun}),
      ));
    }
    // Müşterili gösterim bitince (5 dk sonra) müşterinin ilgisini kaydetmek için hatırlatma.
    for (final r in randevular) {
      if (r.id == null || r.tur != 'gosterim' || r.musteriId == null || r.ilgi.isNotEmpty) continue;
      final zaman = r.bitis.add(const Duration(minutes: 5));
      if (!zaman.isAfter(simdi)) continue;
      out.add(PlanliBildirim(
        _geriBildirimIdBas + r.id!,
        zaman,
        L.t('gb.baslik'),
        L.t('gb.bildirim_metin', {'baslik': r.gorunenBaslik}),
      ));
    }
    // Komisyon alacağı: vade günü sabah haber verilir.
    for (final m in mulkler) {
      final v = m.komisyonVade;
      if (m.id == null || v == null || m.komisyonAnlasma == null) continue;
      final kalan = m.komisyonAnlasma! - m.komisyonTahsil;
      if (kalan <= 0) continue;
      final zaman = DateTime(v.year, v.month, v.day, yetkiSaat);
      if (!zaman.isAfter(simdi)) continue;
      out.add(PlanliBildirim(
        _tahsilIdBas + m.id!,
        zaman,
        L.t('tahsil.bildirim_baslik'),
        L.t('tahsil.bildirim_metin', {
          'baslik': m.baslik,
          'tutar': NumberFormat.currency(locale: L.intlYerel, symbol: '₺', decimalDigits: 0).format(kalan),
        }),
      ));
    }
    // Kira: ödenmemiş ayın ödeme günü sabahı ve gecikirse 3 gün sonra haber verilir.
    final para = NumberFormat.currency(locale: L.intlYerel, symbol: '₺', decimalDigits: 0);
    for (final k in kiralar) {
      if (k.id == null || !k.aktif(simdi)) continue;
      for (final a in [DateTime(simdi.year, simdi.month), DateTime(simdi.year, simdi.month + 1)]) {
        if (!k.kapsar(a.year, a.month) || k.odendi(a.year, a.month)) continue;
        final v = k.vade(a.year, a.month);
        final metin = L.t('kira.bildirim_metin', {'kiraci': k.kiraciAd, 'tutar': para.format(k.aylik)});
        final z1 = DateTime(v.year, v.month, v.day, yetkiSaat);
        final z2 = z1.add(const Duration(days: kiraGecikmeGun));
        if (z1.isAfter(simdi)) {
          out.add(PlanliBildirim(_kiraIdBas + k.id!, z1, L.t('kira.bildirim_baslik'), metin));
          break;
        }
        if (z2.isAfter(simdi)) {
          out.add(PlanliBildirim(_kiraGecikmeIdBas + k.id!, z2, L.t('kira.gecikti_baslik'), metin));
          break;
        }
      }
    }
    out.sort((a, b) => a.zaman.compareTo(b.zaman));
    return out.length > _enFazla ? out.sublist(0, _enFazla) : out;
  }

  /// Eski bildirimleri siler, güncel listeyi yeniden zamanlar. Hata verirse uygulama etkilenmez.
  static Future<void> yenidenKur(
    List<Randevu> randevular,
    List<Hatirlatici> hatirlaticilar,
    int onceDk, {
    List<Mulk> mulkler = const [],
    List<Kira> kiralar = const [],
  }) async {
    if (!desteklenir) return;
    Gunluk.yaz('BİLDİRİM yeniden kuruluyor: ${randevular.length} randevu, ${hatirlaticilar.length} hatırlatıcı, ${kiralar.length} kira');
    try {
      await baslat();
      if (!_hazir) return;
      // Yalnızca bekleyenler silinir; ekranda duran bildirimler (ör. eşleşme) kalır.
      for (final p in await _eklenti.pendingNotificationRequests()) {
        await _eklenti.cancel(p.id);
      }
      final detay = _detay();
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final tam = await android?.canScheduleExactNotifications() ?? false;
      for (final b in plan(randevular, hatirlaticilar, onceDk, DateTime.now(), mulkler: mulkler, kiralar: kiralar)) {
        await _eklenti.zonedSchedule(
          b.id,
          b.baslik,
          b.govde,
          // Tek seferlik bildirimde yalnızca an önemlidir; UTC'ye çevirmek saat dilimi verisi gerektirmez.
          tz.TZDateTime.from(b.zaman, tz.UTC),
          detay,
          // İzin varsa tam dakikasında; yoksa Android'in esnek zamanlamasıyla.
          androidScheduleMode:
              tam ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Bildirimler kurulamadı: $e');
    }
  }

  /// Hemen gösterilen bildirim (ör. yeni mülke uyan müşteriler). Hata verirse sessizce geçilir.
  static Future<void> hemenEslesme(int mulkId, int n, String baslik) async {
    if (!desteklenir || n <= 0) return;
    try {
      await baslat();
      if (!_hazir) return;
      await _eklenti.show(
        _eslesmeIdBas + mulkId,
        L.t('bildirim_ek.eslesme_baslik', {'n': n}),
        L.t('bildirim_ek.eslesme_metin', {'baslik': baslik}),
        _detay(),
      );
    } catch (e) {
      debugPrint('Eşleşme bildirimi gösterilemedi: $e');
    }
  }

  /// Fiyatı düşen mülk, aradığı mülke uyan müşterisi olan danışmana hemen bildirilir.
  static Future<void> fiyatDustu(int mulkId, int n, String baslik, String eski, String yeni) async {
    if (!desteklenir || n <= 0) return;
    try {
      await baslat();
      if (!_hazir) return;
      await _eklenti.show(
        _fiyatIdBas + mulkId,
        L.t('bildirim_ek.fiyat_baslik', {'baslik': baslik}),
        L.t('bildirim_ek.fiyat_metin', {'eski': eski, 'yeni': yeni, 'n': n}),
        _detay(),
      );
    } catch (e) {
      debugPrint('Fiyat bildirimi gösterilemedi: $e');
    }
  }

  static NotificationDetails _detay() => NotificationDetails(
        android: AndroidNotificationDetails(
          _kanal,
          L.t('bildirim.kanal'),
          importance: Importance.high,
          priority: Priority.high,
          sound: const RawResourceAndroidNotificationSound('compass_bildirim'),
          playSound: true,
        ),
        iOS: const DarwinNotificationDetails(sound: 'compass_bildirim.caf'),
      );
}
