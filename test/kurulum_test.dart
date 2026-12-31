// Kurulum sihirbazı: Kur'a kadar hiçbir şey yazılmaz, yönetici kurulumu, izin verilmezse, güncelleme ve silme.
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_kapi.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ofis_kodu.dart';
import 'package:emlak_asistan/masaustu/giris.dart';
import 'package:emlak_asistan/masaustu/kurulum/kurulum_isi.dart';
import 'package:emlak_asistan/masaustu/kurulum/kurulum_sahne.dart';
import 'package:emlak_asistan/masaustu/kurulum/sihirbaz.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AppState s;
  // FotoDeposu klasörünü bir kez bulur; bütün testler aynı kökü kullanır.
  late Directory kok;
  final m = AgMotor.ornek;
  setUpAll(() async {
    await initializeDateFormatting();
    kok = await Directory.systemTemp.createTemp('kurulum_');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => kok.path,
    );
    await FotoDeposu.klasor(); // önbellekteki sonuç bir testin sahte saatine bağlı kalmasın
  });
  tearDownAll(() => kok.delete(recursive: true));

  Future<void> hazirla(WidgetTester t) async {
    t.view.physicalSize = const Size(1008, 594);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => kok.path,
      );
      s = AppState(await Db.open(path: p.join(kok.path, 'a.db')));
      await s.load();
      m.kokKlasor = kok;
      // Motoru sihirbaz kendisi hazırlamalı: 37'de unutulmuştu, test hazırladığı için görülmemişti.
      await s.setAyar('ag_port', '0');
    });
  }

  Future<void> don(WidgetTester t, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> olana(WidgetTester t, bool Function() f) async {
    for (var i = 0; i < 300 && !f(); i++) {
      await don(t, 2);
    }
  }

  Future<void> ac(WidgetTester t, {VoidCallback? bitti}) async {
    await t.pumpWidget(
      ChangeNotifierProvider.value(value: s, child: MaterialApp(home: KurulumSihirbazi(onBitti: bitti ?? () {}))),
    );
    await don(t);
  }

  Future<void> bas(WidgetTester t, String a) async {
    await t.ensureVisible(find.text(L.t(a)).last);
    await t.tap(find.text(L.t(a)).last);
    await don(t);
  }

  Future<void> ara(WidgetTester t) async {
    for (var i = 0; i < 80 && find.text(L.t('kur.araniyor')).evaluate().isNotEmpty; i++) {
      await don(t, 2);
    }
  }

  Future<void> hesapYaz(WidgetTester t) async {
    for (final (i, v) in ['Örnek Emlak', 'Örnek Yönetici', 'Yonetici', 'sifre123', 'sifre123'].indexed) {
      await t.enterText(find.byType(EditableText).at(i), v);
    }
  }

  Future<void> kapat(WidgetTester t) async {
    KurulumIsi.setup = null;
    KurulumIsi.sinama = null;
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await m.sifirla();
      m.kayitlariBirak();
      await s.db.db.close();
      for (final f in kok.listSync().whereType<File>()) {
        f.deleteSync();
      }
    });
  }

  testWidgets('yönetici kurar: Kur\'a kadar hesap yazılmaz, izin verilmezse yalnız ona kurulur', (t) async {
    await hazirla(t);
    KurulumIsi.setup = r'C:\İndirilenler\CompassPro-Kurulum.exe';
    final cagrilar = <List<String>>[];
    KurulumIsi.sinama = (a, f) async {
      cagrilar.add(a);
      if (a.contains('/ALLUSERS')) return 1;
      f(.5);
      f(1);
      return 0;
    };
    await ac(t);
    await bas(t, 'ag.devam');
    await bas(t, 'ag.devam');
    await ara(t);
    await bas(t, 'ag.devam');
    await bas(t, 'giris.olustur');
    expect(find.text(L.t('giris.bos')), findsWidgets);
    await hesapYaz(t);
    await bas(t, 'giris.olustur');
    final kodlar = t.widgetList<SelectableText>(find.byType(SelectableText)).map((w) => w.data!).toList();
    await bas(t, 'ag.devam'); // kaydettim denmeden ilerlemez
    expect(find.text(L.t('kur.nasil')), findsNothing);
    await bas(t, 'kur.kaydettim');
    await bas(t, 'ag.devam');
    expect(Giris.kurulu(s), isFalse);
    expect(s.ayar['ofis_kodu'], isNull);
    await bas(t, 'kur.kur');
    expect(find.text(L.t('kur.izin_yok')), findsOneWidget);
    expect(Giris.kurulu(s), isFalse);
    await bas(t, 'kur.yalniz_ben');
    expect(cagrilar.map((a) => a.last), ['/ALLUSERS', '/CURRENTUSER']);
    expect(cagrilar.first, containsAll(['/VERYSILENT', '/ASAMA=kur', '/TASKS=simge,ag']));
    expect(cagrilar.last, contains('/TASKS=simge')); // izinsiz kurulumda güvenlik duvarı kuralı eklenemez
    t.widget<KurulumSahnesi>(find.byType(KurulumSahnesi)).onBasla();
    await don(t, 12);
    expect(s.ayar['ag_mod'], 'ana');
    expect(s.ayar['ag_gecici'], '1');
    expect(s.ayar['giris_kullanici'], 'yonetici');
    expect(s.ayar['ag_ofis_ad'], 'Örnek Emlak');
    expect(Giris.sifreDogru(s, 'sifre123'), isTrue);
    expect(kodlar, contains(s.ayar['ofis_kodu']));
    expect(kodlar.any((k) => k.length == 14 && OfisKodu.yoneticiDogru(s, k)), isTrue);
    await kapat(t);
  });

  testWidgets('programın içinde dosya kurulmaz; tek başına seçilince hesap ekranına geçilir', (t) async {
    await hazirla(t);
    var bitti = 0;
    await ac(t, bitti: () => bitti++);
    expect(find.text(L.t('kur.hosgeldin')), findsNothing);
    await bas(t, 'kur.tek');
    await bas(t, 'ag.devam');
    expect(s.ayar['ag_mod'], 'tek');
    expect(bitti, 1);
    await kapat(t);
  });

  testWidgets('kurulu bilgisayarda: yanlış şifreyle silinmez, doğruyla her şey silinir', (t) async {
    await hazirla(t);
    await t.runAsync(() async {
      await s.saveMusteri(Musteri(ad: 'Deneme'));
      await s.setAyar('giris_kullanici', 'yonetici');
      await Giris.sifreKaydet(s, 'sifre123');
      await s.setAyar('ag_mod', 'tek');
      await s.setAyar('son_surum', '36.11.122026');
    });
    KurulumIsi.setup = 'x';
    await ac(t);
    await bas(t, 'ag.devam');
    expect(find.text(L.t('kur.kurulu')), findsOneWidget);
    await bas(t, 'kur.yeniden');
    await bas(t, 'ag.devam');
    await bas(t, 'kur.yedeksiz_devam');
    await bas(t, 'kur.anladim');
    await t.enterText(find.byType(EditableText).first, 'yanlis');
    await bas(t, 'kur.sil_yukle');
    expect(s.musteriler, hasLength(1));
    await t.enterText(find.byType(EditableText).first, 'sifre123');
    await bas(t, 'kur.sil_yukle');
    await olana(t, () => find.text(L.t('kur.kim')).evaluate().isNotEmpty);
    expect(s.musteriler, isEmpty);
    expect(Giris.kurulu(s), isFalse);
    expect(s.ayar['ag_mod'], isNull);
    expect(find.text(L.t('kur.kim')), findsOneWidget);
    await kapat(t);
  });

  testWidgets('güncellemede önce yedek alınır, kayıtlar ve seçilmiş yer korunur', (t) async {
    await hazirla(t);
    late String yedekler;
    await t.runAsync(() async {
      yedekler = p.join(kok.path, 'yedek');
      await s.setAyar('oto_yedek_klasor', yedekler);
      await s.saveMusteri(Musteri(ad: 'Deneme'));
      await s.setAyar('giris_kullanici', 'yonetici');
      await Giris.sifreKaydet(s, 'sifre123');
      await s.setAyar('ag_mod', 'tek');
      await s.setAyar('son_surum', '36.11.122026');
      await File(p.join(kok.path, 'kurulum.json')).writeAsString(r'{"yer":"D:\\Programlar\\Compass Pro","herkes":true}');
    });
    KurulumIsi.setup = 'x';
    List<String>? arg;
    KurulumIsi.sinama = (a, f) async {
      arg = a;
      f(1);
      return 0;
    };
    await ac(t);
    await bas(t, 'ag.devam');
    await bas(t, 'ag.devam');
    await olana(t, () => arg != null);
    expect(arg, contains(r'/DIR=D:\Programlar\Compass Pro'));
    expect(arg!.any((a) => a.startsWith('/TASKS=') && a.contains('simge')), isFalse); // silinen simge geri gelmesin
    expect(Directory(yedekler).listSync().where((f) => f.path.endsWith('.compassofis')), hasLength(1));
    t.widget<KurulumSahnesi>(find.byType(KurulumSahnesi)).onBasla();
    await don(t);
    expect(find.text(L.t('kur.guncellendi')), findsOneWidget);
    expect(s.musteriler, hasLength(1));
    expect(Giris.kurulu(s), isTrue);
    await kapat(t);
  });

  testWidgets('programın içinden yönetici kurulumu: az önce belirlenen şifre yeniden sorulmaz', (t) async {
    await hazirla(t);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: const MaterialApp(home: AgKapisi(child: Scaffold(body: Text('ANA EKRAN')))),
      ),
    );
    await don(t);
    await bas(t, 'ag.devam');
    await ara(t);
    await bas(t, 'ag.devam');
    await hesapYaz(t);
    await bas(t, 'giris.olustur');
    await bas(t, 'kur.kaydettim');
    await bas(t, 'ag.devam');
    await olana(t, () => find.text('ANA EKRAN').evaluate().isNotEmpty && m.ana);
    expect(find.text('ANA EKRAN'), findsOneWidget);
    expect(KurulumSihirbazi.suruyor, isFalse);
    // Danışman isteği yöneticinin ekranında açılır, onaylanınca kalkar.
    await olana(t, () => m.depo != null);
    await t.runAsync(
      () => m.depo!.istekEkle({
        'kullanici': 'ayse', 'ad': 'Ayşe', 'tuz': 't', 'ozet': 'o', 'cihaz': 'c', 'gizli': 'g' * 40, //
      }),
    );
    await t.runAsync(m.istekleriYenile);
    await don(t);
    expect(find.text('Ayşe (ayse)'), findsOneWidget);
    await bas(t, 'kur.onayla');
    await olana(t, () => m.istekler.isEmpty);
    await don(t);
    expect(find.text('Ayşe (ayse)'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(TelSunucu.ornek.durdur);
    await kapat(t);
  });

  test('sürüm numarası ve kurulum yolu okunur', () {
    expect(KurulumIsi.surumNo('37.12.122026'), 37);
    expect(KurulumIsi.surumNo(''), 0);
    KurulumIsi.oku(['--kurulum=C:\\a b\\k.exe']);
    expect(KurulumIsi.setup, 'C:\\a b\\k.exe');
    KurulumIsi.setup = null;
  });
}
