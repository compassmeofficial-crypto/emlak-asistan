// iPhone simülatöründe gerçek uygulamayı gezer (uydurma verilerle). "EKRAN:" satırında iş akışı ekran görüntüsü alır.
// ignore_for_file: avoid_print
import 'dart:async';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/bildirim.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/kira.dart';
import 'package:emlak_asistan/main.dart' as app;
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/paywall.dart';
import 'package:emlak_asistan/screens/profile_screen.dart';
import 'package:emlak_asistan/services/pdf_service.dart';
import 'package:emlak_asistan/tur.dart';
import 'package:emlak_asistan/yedek_uyari.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('uygulama iPhone\'da açılır, kayıtlar durur, ekranlar gezilir', (t) async {
    Future<void> bekle(int sn) async {
      for (var i = 0; i < sn * 4; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    Future<void> ekran(String ad) async {
      print('EKRAN:$ad');
      await bekle(8); // ekran görüntüsü birkaç saniye geç alınabiliyor
    }

    final s = AppState(await Db.open());
    await s.load();
    for (final a in [kTurGorulduAnahtari, 'yedek_bilgi_goruldu', 'bildirim_izin_soruldu', 'tam_alarm_soruldu']) {
      await s.setAyar(a, '1');
    }
    await s.setAyar('son_yedek', DateTime.now().toIso8601String());
    final m = Mulk(baslik: 'Örnek Mah. 3+1 Daire', il: 'İstanbul', ilce: 'Kadıköy', mahalle: 'Örnek', m2: 120, oda: 3, binaYasi: 5, fiyat: 9500000, enlem: 40.98, boylam: 29.03);
    expect(await s.saveMulk(m), isNull);
    expect(await s.saveMusteri(Musteri(ad: 'Deneme Alıcı', telefon: '05000000000')), isNull);
    await s.saveKira(Kira(mulkId: s.mulkler.first.id, kiraciAd: 'Deneme Kiracı', aylik: 30000, odemeGunu: 5));
    await s.saveRandevu(Randevu(baslik: 'Örnek gösterim', baslangic: DateTime.now().add(const Duration(hours: 5)), mulkId: s.mulkler.first.id));
    expect((s.mulkler.length, s.musteriler.length), (1, 1));

    unawaited(app.main());
    for (var i = 0; i < 60 && find.byType(NavigationDestination).evaluate().isEmpty; i++) {
      await bekle(1);
    }
    expect(find.byType(NavigationDestination), findsWidgets);
    // Çentik payı alt menüye eklenmemeli (menü 80, altta ayrı güvenli alan şeridi var).
    expect(t.getSize(find.byType(NavigationBar)).height, lessThan(90));
    await bekle(4);
    await ekran('01-bugun');
    final n = find.byType(NavigationDestination).evaluate().length;
    for (var i = 1; i < n; i++) {
      await t.tap(find.byType(NavigationDestination).at(i));
      await bekle(2);
      await ekran('0${i + 1}-sekme');
    }
    final c = t.element(find.byType(Scaffold).first);

    unawaited(Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen(yedegeGit: true))));
    await bekle(2);
    await ekran('06-yedek');
    Navigator.of(c).pop();
    await bekle(2);

    unawaited(showPaywall(c));
    await bekle(3);
    await ekran('07-pro');
    final kosul = find.text('Kullanım koşulları');
    if (kosul.evaluate().isNotEmpty) await t.ensureVisible(kosul);
    await bekle(1);
    await ekran('08-pro-alt');
    Navigator.of(c).pop();
    await bekle(2);

    unawaited(YedekUyari.bilgi(c));
    await bekle(2);
    await ekran('09-saklama');
    Navigator.of(c).pop();
    await bekle(1);

    // Bildirim ve PDF gerçek iPhone koduyla çalışır mı
    await Bildirimler.yenidenKur(s.randevular, s.hatirlaticilar, 60, mulkler: s.mulkler, kiralar: s.kiralar);
    print('BİLDİRİM izin: ${await Bildirimler.izinVar()}');
    final pdf = await PdfService.propertyPdfBytes(mulk: s.mulkler.first, danisman: 'Deneme', ofis: '', telefon: '');
    expect(pdf.length, greaterThan(10000));
    print('PDF ${pdf.length} bayt');
    unawaited(PdfService.shareBytes(pdf, 'Örnek sunum', text: 'Örnek').catchError((Object e) => print('PAYLAŞIM HATASI $e')));
    await bekle(4);
    await ekran('10-paylasim');
  }, timeout: const Timeout(Duration(minutes: 15)));
}
