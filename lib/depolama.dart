import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

import 'app_state.dart';
import 'l10n.dart';
import 'yedek.dart';

/// Telefonun ortak depolamasındaki CompassPro klasörüne otomatik tam yedek.
/// Uygulama silinip yeniden kurulsa da klasör kalır; kurulumdan sonra geri yüklenebilir.
/// Android 11+ için "tüm dosyalara erişim" izni gerekir; yalnızca bu yedek için kullanılır.
class Depolama {
  static bool get destekli => !kIsWeb && Platform.isAndroid;

  static const kokYol = '/storage/emulated/0/CompassPro';
  static const dosyaAdi = 'CompassPro-otomatik-yedek.zip';

  /// En sık bu kadar saatte bir otomatik yedek alınır.
  static const aralikSaat = 12;

  static bool _calisiyor = false;

  static Future<bool> izinVar() async {
    if (!destekli) return false;
    try {
      return await Permission.manageExternalStorage.isGranted || await Permission.storage.isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> izinIste() async {
    if (!destekli) return false;
    try {
      var d = await Permission.manageExternalStorage.request();
      if (!d.isGranted) d = await Permission.storage.request();
      return d.isGranted || await izinVar();
    } catch (_) {
      return false;
    }
  }

  static File get yedekDosyasi => File(p.join(kokYol, dosyaAdi));

  /// Tam yedeği (kayıtlar, fotoğraflar, videolar) telefondaki CompassPro klasörüne yazar.
  static Future<bool> yedekle(AppState s) async {
    if (_calisiyor || !await izinVar()) return false;
    _calisiyor = true;
    try {
      final r = await Yedek.olustur(s);
      final zip = r.dosya;
      if (zip == null) return false;
      final klasor = Directory(kokYol);
      if (!await klasor.exists()) await klasor.create(recursive: true);
      final yeni = File('${yedekDosyasi.path}.yeni');
      await zip.copy(yeni.path);
      if (await yedekDosyasi.exists()) await yedekDosyasi.delete();
      await yeni.rename(yedekDosyasi.path);
      try {
        await zip.delete();
      } catch (_) {}
      await s.setAyar('oto_yedek_zaman', DateTime.now().toIso8601String());
      return true;
    } catch (_) {
      return false;
    } finally {
      _calisiyor = false;
    }
  }

  static DateTime? sonOtomatik(AppState s) => DateTime.tryParse(s.ayar['oto_yedek_zaman'] ?? '');

  /// Açılışta: izin iste (bir kez), yeni kurulumda telefondaki yedeği öner, gerekirse yedek al.
  static Future<void> baslat(BuildContext context, AppState s) async {
    if (!destekli) return;
    if (!await izinVar()) {
      if (s.ayar['depo_izin_soruldu'] == '1') return;
      await s.setAyar('depo_izin_soruldu', '1');
      if (!context.mounted) return;
      final tamam = await izinDiyalogu(context);
      if (!tamam || !context.mounted) return;
      if (!await izinIste()) return;
    }
    if (!context.mounted) return;
    if (s.mulkler.isEmpty && s.musteriler.isEmpty && await yedekDosyasi.exists()) {
      await _geriYukleSor(context, s);
      return;
    }
    final son = sonOtomatik(s);
    if (son == null || DateTime.now().difference(son).inHours >= aralikSaat) {
      await Future<void>.delayed(const Duration(seconds: 5));
      await yedekle(s);
    }
  }

  /// İzin nedenini anlatır; kullanıcı kabul ederse true.
  static Future<bool> izinDiyalogu(BuildContext context) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('depo.baslik')),
        content: Text(L.t('depo.neden')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('depo.simdi_degil'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('depo.izin_ver'))),
        ],
      ),
    );
    return r ?? false;
  }

  static Future<void> _geriYukleSor(BuildContext context, AppState s) async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('depo.bulundu_baslik')),
        content: Text(L.t('depo.bulundu_metni')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('depo.simdi_degil'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('depo.geri_yukle'))),
        ],
      ),
    );
    if (evet != true || !context.mounted) return;
    final metin = ValueNotifier<String>(L.t('profile.yedek_aciliyor'));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: ValueListenableBuilder<String>(valueListenable: metin, builder: (_, t, __) => Text(t))),
        ]),
      ),
    );
    YedekOnizleme? o;
    String? hata;
    try {
      o = await Yedek.ac(yedekDosyasi);
      await Yedek.geriYukle(s, o, ilerleme: (t) => metin.value = t);
    } catch (e) {
      hata = '$e';
    } finally {
      await o?.temizle();
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hata == null ? L.t('depo.geri_yuklendi') : L.t('profile.geri_yuklenemedi', {'hata': hata}))));
  }
}
