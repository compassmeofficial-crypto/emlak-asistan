import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import 'l10n.dart';
import 'models.dart';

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
  static const _enFazla = 60;

  static final _eklenti = FlutterLocalNotificationsPlugin();
  static bool _hazir = false;

  static bool get desteklenir => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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
    DateTime simdi,
  ) {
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
    out.sort((a, b) => a.zaman.compareTo(b.zaman));
    return out.length > _enFazla ? out.sublist(0, _enFazla) : out;
  }

  /// Eski bildirimleri siler, güncel listeyi yeniden zamanlar. Hata verirse uygulama etkilenmez.
  static Future<void> yenidenKur(
    List<Randevu> randevular,
    List<Hatirlatici> hatirlaticilar,
    int onceDk,
  ) async {
    if (!desteklenir) return;
    try {
      await baslat();
      if (!_hazir) return;
      await _eklenti.cancelAll();
      final detay = NotificationDetails(
        android: AndroidNotificationDetails(
          _kanal,
          L.t('bildirim.kanal'),
          importance: Importance.high,
          priority: Priority.high,
          sound: const RawResourceAndroidNotificationSound('compass_bildirim'),
          playSound: true,
        ),
      );
      final android = _eklenti.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final tam = await android?.canScheduleExactNotifications() ?? false;
      for (final b in plan(randevular, hatirlaticilar, onceDk, DateTime.now())) {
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
}
