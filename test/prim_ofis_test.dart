// Prim ofis ağında: yönetici oranı belirler, danışman yalnızca kendi primini alır; pencere hesabı yapar.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ofis_ui.dart';
import 'package:emlak_asistan/masaustu/ag/prim.dart';
import 'package:emlak_asistan/masaustu/gelir.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializeDateFormatting);
  late Directory kok;

  Future<AppState> ac(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, '$ad.db')));
    await s.load();
    await s.setPro(true);
    return s;
  }

  Future<Mulk> satis(AppState s) async {
    await s.saveMulk(Mulk(baslik: 'Deniz manzaralı daire', durum: 'satildi', kapanisFiyat: 10000000, kapanisTarih: DateTime.now()));
    return s.mulkler.first;
  }

  Future<void> hazirlik() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('prim_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
  }

  test('danışman kendi primini görür, ötekinin oranını ve ilgisiz işi görmez', () async {
    await hazirlik();
    final anaS = await ac('ana'), bagliS = await ac('bagli');
    final ana = AgMotor()..kokKlasor = Directory(p.join(kok.path, 'ana'));
    final bagli = AgMotor()..kokKlasor = Directory(p.join(kok.path, 'bagli'));
    await ana.hazirla(anaS);
    await bagli.hazirla(bagliS);
    await anaS.setAyar('giris_kullanici', 'patron');
    await anaS.setAyar('ag_port', '0');
    await ana.anaKur();
    expect(await ana.kullaniciEkle('ayse', 'Örnek Ayşe', 'GIZLI-SIFRE', 'danisman'), isNull);
    final m = await satis(anaS);
    await ana.primOraniKaydet('ayse', const PrimOrani(40));
    await ana.primOraniKaydet('veli', const PrimOrani(55));
    const kayit = Prim(
      alici: 'ayse',
      satici: 'veli',
      aliciBedel: 2,
      saticiBedel: 2,
      aliciOran: PrimOrani(40),
      saticiOran: PrimOrani(55),
    );
    await ana.primKaydet(m.id!, kayit);
    expect(ana.primi('ayse', m, 400000), 80000);
    expect(ana.primi('veli', m, 400000), 110000);
    expect(ana.satisYapan(m), {'ayse', 'veli'});
    // Aynı kişiye ikinci kez oran yazılınca yeni satır açılmaz.
    await ana.primOraniKaydet('ayse', const PrimOrani(45));
    expect(await anaS.db.db.query('ag_prim_oran'), hasLength(2));

    Future<void> bekle(bool Function() f) async {
      for (var i = 0; i < 100 && !f(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(f(), isTrue);
    }

    expect(await bagli.baglan('127.0.0.1:${ana.sunucu!.port}', 'ayse', 'GIZLI-SIFRE', iz: ana.sunucu!.kimlik.iz), isNull);
    await bekle(() => bagli.bagli && bagli.primler.isNotEmpty);
    expect(bagli.primi('ayse', m, 400000), 80000);
    expect(bagli.primler[m.id]!.saticiOran.oran, 0);
    expect(bagli.primOranlari.keys, ['ayse']);
    await expectLater(bagli.primKaydet(m.id!, kayit), throwsA(isA<YetkiYok>()));
    await expectLater(bagli.primOraniKaydet('ayse', const PrimOrani(90)), throwsA(isA<YetkiYok>()));

    // Haritadaki müşteri yeri iki yöne geçer; silinince ötekinde de silinir.
    await anaS.saveMusteri(Musteri(ad: 'Örnek Müşteri'));
    await ana.konumKaydet(anaS.musteriler.single.id!, 'arama', 37.1, 27.2, 'Bodrum');
    await bekle(() => bagli.musteriKonumlari.length == 1);
    await bagli.konumKaydet(bagliS.musteriler.single.id!, 'adres', 37.3, 27.4, '');
    await bekle(() => ana.musteriKonumlari.length == 2);
    await ana.konumSil(ana.musteriKonumlari.firstWhere((k) => k.tur == 'arama').id);
    await bekle(() => bagli.musteriKonumlari.length == 1);
    expect(bagli.musteriKonumlari.single.tur, 'adres');

    // İş başka danışmana geçince eski kopya silinir.
    await ana.primKaydet(m.id!, const Prim(alici: 'veli', satici: 'veli', aliciBedel: 2, saticiBedel: 2));
    await bekle(() => bagli.primler.isEmpty);

    await bagli.sifirla();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await ana.sifirla();
    await bagliS.db.db.close();
    await anaS.db.db.close();
    await kok.delete(recursive: true);
  });

  testWidgets('pencere: sabit oran kendiliğinden gelir, toplam ve ofis payı doğru, kaydeder', (t) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ag = AgMotor.ornek;
    late AppState s;
    late Mulk m;
    await t.runAsync(() async {
      await hazirlik();
      s = await ac('tek');
      ag.kokKlasor = Directory(p.join(kok.path, 'tek'));
      await ag.hazirla(s);
      await s.setAyar('giris_kullanici', 'patron');
      m = await satis(s);
      await ag.primOraniKaydet('ayse', const PrimOrani(40));
      await ag.primOraniKaydet('veli', const PrimOrani(50));
    });
    ag.adlar = {'ayse': 'Örnek Ayşe', 'veli': 'Örnek Veli'};
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(onPressed: () => primPenceresi(c, Komisyon(s), m), child: const Text('aç')),
      ),
    ));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    Future<void> sec(String anahtar, String ad) async {
      await t.tap(find.byKey(ValueKey('prim-$anahtar-kim')));
      await t.pumpAndSettle();
      await t.tap(find.text(ad).last);
      await t.pumpAndSettle();
    }

    await sec('alici', 'Örnek Ayşe');
    await sec('satici', 'Örnek Veli');
    for (final x in ['80.000', '100.000', '400.000', '220.000']) {
      expect(find.textContaining(x), findsOneWidget, reason: x);
    }
    expect(t.takeException(), isNull);
    // Ofisin payı eksiye düşerse kaydedilemez.
    FilledButton dugme() => t.widget(find.byKey(const ValueKey('prim-kaydet')));
    await t.enterText(find.byKey(const ValueKey('prim-alici-oran')), '300');
    await t.pump();
    expect(dugme().onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('prim-alici-oran')), '37,5');
    await t.pump();
    expect(find.textContaining('75.000'), findsOneWidget);
    await t.runAsync(() async {
      dugme().onPressed!();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('prim-kaydet')), findsNothing);
    expect(ag.primler[m.id]!.aliciOran.oran, 37.5);
    expect(s.mulkler.first.komisyonAnlasma, 400000);

    // Yönetici sabit oranı kişinin hedef penceresinden değiştirir.
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () => hedefPenceresi(c, 'ayse'), child: const Text('hedef'))),
    ));
    await t.tap(find.text('hedef'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, '40'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('prim-sabit')), '42,5');
    await t.runAsync(() async {
      t.widget<FilledButton>(find.byType(FilledButton)).onPressed!();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(ag.primOranlari['ayse']!.oran.oran, 42.5);
    await t.runAsync(() async {
      await ag.sifirla();
      await s.db.db.close();
      await kok.delete(recursive: true);
    });
  });
}
