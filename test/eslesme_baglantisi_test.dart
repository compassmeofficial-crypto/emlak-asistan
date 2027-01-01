// Karekod telefonun kendi kamerasından okutulunca: bağlantı tanınır, bilgiler gösterilir, onaysız eşleşmez.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/tel/eslesme_baglantisi.dart';
import 'package:emlak_asistan/tel/eslestir_ekrani.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const anahtar = '0123456789abcdef0123456789abcdef';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('yeni ve eski karekod aynı bilgileri taşır', () {
    String k(String Function({required String anahtar, required String iz, required String ad, required List<String> adresler, int? port}) f) =>
        f(anahtar: anahtar, iz: 'i' * 43, ad: 'Işık Ofis & 1#', adresler: ['192.168.1.5', '10.0.0.2'], port: 47832);
    final yeni = k(TelSabit.karekod), eski = k(TelSabit.eskiKarekod);
    expect(yeni, startsWith('https://compasspro.com.tr/eslestir#'));
    expect(eski, startsWith('compasspro://eslestir?'));
    final y = TelSabit.coz(yeni)!;
    expect(y, TelSabit.coz(eski));
    expect(y, {'k2': anahtar, 'f': 'i' * 43, 'c': 'Işık Ofis & 1#', 'a': '192.168.1.5,10.0.0.2', 'p': '47832'});
    // Siteye giden kısımda (# öncesi) hiçbir bilgi yok.
    expect(Uri.parse(yeni).replace(fragment: '').toString(), 'https://compasspro.com.tr/eslestir#');
  });

  test('başka adresler tanınmaz', () {
    const b = 'k2=$anahtar&f=x';
    for (final a in [
      '/', '', 'https://compasspro.com.tr/', 'https://compasspro.com.tr/eslestir', 'https://compasspro.com.tr/eslestir?$b',
      'http://compasspro.com.tr/eslestir#$b', 'https://compasspro.com.tr.kotu.com/eslestir#$b',
      'https://kotu.com/eslestir#$b', 'compasspro://baska?$b', 'https://compasspro.com.tr/eslestir#%zz',
    ]) {
      expect(TelSabit.coz(a), isNull, reason: a);
    }
  });

  test('uygulama içi okuyucu yeni ve eski karekodu okur, yanındaki başka karekodları atlar', () {
    const yeni = 'https://compasspro.com.tr/eslestir#k2=$anahtar', eski = 'compasspro://eslestir?k2=$anahtar';
    expect(eslesmeKodu(['https://baska.com', null, yeni]), yeni);
    expect(eslesmeKodu([eski]), eski);
    expect(eslesmeKodu(['WIFI:T:WPA;S:x;;', 'https://compasspro.com.tr/']), isNull);
  });

  testWidgets('kameradan gelen bağlantı bir kez alınır, bizim olmayan bırakılır', (w) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    String? sirada = 'https://baska.com/x';
    w.binding.defaultBinaryMessenger.setMockMethodCallHandler(EslesmeBaglantisi.kanal, (_) async {
      final s = sirada;
      sirada = null;
      return s;
    });
    final b = EslesmeBaglantisi.ornek..baslat();
    await w.pump();
    expect(b.bekleyen.value, isNull);
    sirada = 'https://compasspro.com.tr/eslestir#k2=$anahtar';
    for (final d in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      w.binding.handleAppLifecycleStateChanged(d);
    }
    await w.pump();
    expect(b.bekleyen.value, contains(anahtar));
    b.bekleyen.value = null;
    await b.al();
    expect(b.bekleyen.value, isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('sayfa kodla açılınca bilgisayar bilgileri gösterilir, "Eşleştir"e basılmadan eşleşmez', (w) async {
    final t = TelIstemci.ornek;
    final yollar = <String>[];
    late AppState s;
    late HttpServer sunucu;
    late Directory kok;
    final kimlik = TelSertifika.uret();
    await w.runAsync(() async {
      HttpOverrides.global = null;
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('baglanti_');
      s = AppState(await Db.open(path: p.join(kok.path, 't.db')));
      await s.load();
      await s.setAyar('yetki_no', '4801234');
      sunucu = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, kimlik.sunucu());
      sunucu.listen((r) async {
        await r.drain<void>();
        yollar.add(r.uri.path);
        r.response.write(jsonEncode(r.uri.path == '/tel/tanis'
            ? {'talep': 'x', 'ad': 'OFIS-PC', 'kisi': 'Raina', 'ofis': 'Kara', 'yetki': '1234'}
            : {'ozet': TelSabit.anahtarOzeti(anahtar)}));
        await r.response.close();
      });
      await t.baslat(s);
    });
    final kod = TelSabit.karekod(anahtar: anahtar, iz: kimlik.iz, ad: 'OFIS-PC', adresler: ['127.0.0.1'], port: sunucu.port);
    await w.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AppState>.value(value: s), ChangeNotifierProvider<TelIstemci>.value(value: t)],
      child: MaterialApp(home: EslestirEkrani(kod: kod)),
    ));
    for (var i = 0; i < 60 && find.text('OFIS-PC').evaluate().isEmpty; i++) {
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await w.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('OFIS-PC'), findsOneWidget);
    expect(find.text(L.t('tel.eslestir_dugme')), findsWidgets);
    expect(yollar, contains('/tel/tanis'));
    expect(yollar, isNot(contains('/tel/esle')));
    expect(t.eslesti, isFalse);
    await w.pumpWidget(const SizedBox());
    await w.runAsync(() async {
      await sunucu.close(force: true);
    });
  });

  testWidgets('kamerayla üçüncü kez olmayınca uygulamanın içinden okutmaya yönlendirir', (w) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final t = TelIstemci.ornek;
    late AppState s;
    await w.runAsync(() async {
      s = AppState(await Db.open(path: inMemoryDatabasePath));
      await s.load();
      await s.setAyar('yetki_no', '1234');
      await t.baslat(s);
    });
    final kod = TelSabit.karekod(anahtar: anahtar, iz: 'i' * 43, ad: 'OFIS-PC', adresler: ['127.0.0.1'], port: 1);
    for (var n = 1; n <= 3; n++) {
      // Kamera her seferinde sayfayı yeniden açabilir.
      await w.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [ChangeNotifierProvider<AppState>.value(value: s), ChangeNotifierProvider<TelIstemci>.value(value: t)],
        child: MaterialApp(home: EslestirEkrani(kod: kod)),
      ));
      for (var i = 0; i < 200 && find.text(L.t('tel.olmadi')).evaluate().isEmpty; i++) {
        await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await w.pump(const Duration(milliseconds: 50));
      }
      expect(find.text(L.t('tel.ulasilamadi')), n < 3 ? findsOneWidget : findsNothing, reason: '$n');
      expect(find.text(L.t('tel.uc_deneme')), n < 3 ? findsNothing : findsOneWidget, reason: '$n');
      expect(find.text(L.t(n < 3 ? 'tel.tekrar_tarat' : 'tel.tarat')), findsOneWidget, reason: '$n');
    }
    await w.pumpWidget(const SizedBox());
  });
}
