// Gerçek bir ofis gibi: ana makine (patron) ve iki danışman. Ofis özelliklerinin hepsi ağ üzerinden denenir.
import 'dart:async';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ag_ortak.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState anaS, ayseS, veliS;
  late AgMotor ana, ayse, veli;

  Future<AppState> ac(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, '$ad.db')));
    await s.load();
    await s.setPro(true);
    return s;
  }

  AgMotor motor(String ad) => AgMotor()..kokKlasor = Directory(p.join(kok.path, ad));

  Future<void> bekle(bool Function() f, String ne) async {
    for (var i = 0; i < 100 && !f(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(f(), isTrue, reason: ne);
  }

  setUpAll(() async {
    await initializeDateFormatting();
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('ofis_ozellik_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    anaS = await ac('ana');
    ayseS = await ac('ayse');
    veliS = await ac('veli');
    ana = motor('ana');
    ayse = motor('ayse');
    veli = motor('veli');
    await ana.hazirla(anaS);
    await ayse.hazirla(ayseS);
    await veli.hazirla(veliS);
    await anaS.setAyar('giris_kullanici', 'patron');
    await anaS.setAyar('ag_port', '0');
    await ana.anaKur();
    expect(await ana.kullaniciEkle('ayse', 'Örnek Ayşe', 'ORNEK-SIFRE', 'danisman'), isNull);
    expect(await ana.kullaniciEkle('veli', 'Örnek Veli', 'ORNEK-SIFRE', 'danisman'), isNull);
    for (final (m, k) in [(ayse, 'ayse'), (veli, 'veli')]) {
      expect(await m.baglan('127.0.0.1:${ana.sunucu!.port}', k, 'ORNEK-SIFRE', iz: ana.sunucu!.kimlik.iz), isNull);
      await bekle(() => m.bagli, '$k bağlanır');
    }
  });

  tearDownAll(() async {
    await ayse.sifirla();
    await veli.sifirla();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await ana.sifirla();
    for (final s in [ayseS, veliS, anaS]) {
      await s.db.db.close();
    }
    await kok.delete(recursive: true);
  });

  Future<Mulk> ortakMulk(String ad) async {
    await anaS.saveMulk(Mulk(baslik: ad, fiyat: 5000000));
    await bekle(() => [ayseS, veliS].every((s) => s.mulkler.any((m) => m.baslik == ad)), '$ad herkese geçer');
    return anaS.mulkler.firstWhere((m) => m.baslik == ad);
  }

  test('yetki: danışman mülk silemez, sorumlu atayamaz, hedef koyamaz; yönetici yetkiyi açınca silebilir', () async {
    final m = await ortakMulk('Yetki evi');
    final onda = ayseS.mulkler.firstWhere((x) => x.baslik == 'Yetki evi');
    await expectLater(ayseS.deleteMulk(onda.id!), throwsA(isA<YetkiYok>()));
    await expectLater(ayse.sorumluAta('mulk', m.id!, 'ayse', kayitAdi: 'x'), throwsA(isA<YetkiYok>()));
    await expectLater(ayse.hedefKaydet('ayse', DateTime.now(), 1, 1), throwsA(isA<YetkiYok>()));
    await ana.kullaniciGuncelle('ayse', yetkiler: {...Yetki.rol('danisman'), Yetki.mulkSil: true});
    await bekle(() => ayse.yetkili(Yetki.mulkSil), 'yetki hemen geçer');
    await ayseS.deleteMulk(onda.id!);
    await bekle(() => !anaS.mulkler.any((x) => x.baslik == 'Yetki evi'), 'silme ofise geçer');
  });

  test('yeni müşteriler danışmanlara sırayla ve eksiksiz dağıtılır; danışmanın eklediği kendisinde kalır', () async {
    await ana.dagitimAyarla(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (var i = 0; i < 6; i++) {
      await anaS.saveMusteri(Musteri(ad: 'Sıra $i'));
    }
    List<String?> kimde() => [
      for (final m in anaS.musteriler.where((m) => m.ad.startsWith('Sıra'))) ana.sorumlu('musteri', m.id),
    ];
    await bekle(() => !kimde().contains(null), 'hiçbiri sahipsiz kalmaz');
    expect(kimde().where((k) => k == 'ayse'), hasLength(3));
    expect(kimde().where((k) => k == 'veli'), hasLength(3));
    await veliS.saveMusteri(Musteri(ad: 'Veli getirdi'));
    await bekle(() {
      final m = anaS.musteriler.where((m) => m.ad == 'Veli getirdi').firstOrNull;
      return m != null && ana.sorumlu('musteri', m.id) == 'veli';
    }, 'ekleyende kalır');
    await ana.dagitimAyarla(false);
  });

  test('sadece kendi müşterisini görsün: ötekinin müşterisi bilgisayarına hiç gelmez', () async {
    await ana.kullaniciGuncelle('veli', yetkiler: {...Yetki.rol('danisman'), Yetki.sadeceKendi: true});
    await bekle(
      () => veliS.musteriler.isNotEmpty && veliS.musteriler.every((m) => veli.kimin('musteri', m.id) == 'veli'),
      'ötekinin kayıtları kalkar',
    );
    expect(ayseS.musteriler.length, greaterThan(veliS.musteriler.length));
    // Sorumlusu değişen müşteri bütün geçmişiyle yeni danışmana gider, eskisinden kalkar.
    final m = anaS.musteriler.firstWhere((m) => ana.sorumlu('musteri', m.id) == 'ayse');
    await anaS.addAktivite(Aktivite(musteriId: m.id!, tur: 'not', not: 'Örnek görüşme'));
    await bekle(() => ayseS.musteriler.any((x) => x.id == m.id), 'ayse görür');
    await ana.sorumluAta('musteri', m.id!, 'veli', kayitAdi: m.ad);
    await bekle(() => veliS.musteriler.any((x) => x.id == m.id), 'atanan müşteri gelir');
    expect(await veliS.db.all('aktivite', where: 'musteri_id = ?', args: [m.id]), hasLength(1));
    await ana.sorumluAta('musteri', m.id!, 'ayse', kayitAdi: m.ad);
    await bekle(() => !veliS.musteriler.any((x) => x.id == m.id), 'geri alınan müşteri kalkar');
    expect(await veliS.db.all('aktivite', where: 'musteri_id = ?', args: [m.id]), isEmpty);
    await ana.kullaniciGuncelle('veli', yetkiler: Yetki.rol('danisman'));
    await bekle(() => veliS.musteriler.length == anaS.musteriler.length, 'yetki kalkınca hepsi yeniden gelir');
  });

  test('anahtar kimde: danışman alınca herkes görür, teslim edince ofise döner', () async {
    final m = await ortakMulk('Anahtarlı ev');
    await ayse.anahtarIslem(m.id!, 'aldi');
    await bekle(() => ana.anahtarKimde(m.id)?.kim == 'ayse' && veli.anahtarKimde(m.id)?.kim == 'ayse', 'herkes görür');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await ayse.anahtarIslem(m.id!, 'teslim');
    await bekle(() => ana.anahtarKimde(m.id) == null && veli.anahtarKimde(m.id) == null, 'ofise döner');
  });

  test('hedef ve ekip performansı: yönetici koyar, danışman görür, satış hedefe işler', () async {
    final ay = DateTime.now();
    await ana.hedefKaydet('ayse', ay, 5, 2);
    await bekle(() => ayse.hedef('ayse', ay) == (portfoy: 5, satis: 2), 'hedef geçer');
    final once = ana.ayIlerleme('ayse', ay);
    await ayseS.saveMulk(Mulk(baslik: 'Ayşe portföyü', durum: 'satildi', kapanisFiyat: 1000000, kapanisTarih: ay));
    await bekle(() => ana.ayIlerleme('ayse', ay).satis == once.satis + 1, 'yöneticide satış artar');
    expect(ana.ayIlerleme('ayse', ay).portfoy, once.portfoy + 1);
  });

  test('komisyon paylaşımı: getiren ve satan payları hesaplanır, danışman değiştiremez', () async {
    final m = await ortakMulk('Paylaşımlı ev');
    await ana.komisyonKaydet(m.id!, 'ayse', 'veli', 20, 30);
    expect(ana.primi('ayse', m, 100000), 20000);
    expect(ana.primi('veli', m, 100000), 30000);
    await expectLater(ayse.komisyonKaydet(m.id!, 'ayse', 'ayse', 50, 50), throwsA(isA<YetkiYok>()));
  });

  test('talimat herkese gider, kimin okuduğu görünür', () async {
    await ana.mesajGonder('grup', 'talimat', 'Örnek talimat');
    bool geldi(AgMotor m) => m.mesajlar.any((x) => x.metin == 'Örnek talimat');
    await bekle(() => geldi(ayse) && geldi(veli), 'ikisine de gelir');
    await ayse.okundu('grup');
    AgMesaj anadaki() => ana.mesajlar.firstWhere((x) => x.metin == 'Örnek talimat');
    await bekle(() => anadaki().okuyanlar.contains('ayse'), 'okudu görünür');
    expect(anadaki().okuyanlar, isNot(contains('veli')));
  });

  test('aynı kaydı iki kişi birden düzenleyemez; bırakınca açılır', () async {
    final m = await ortakMulk('Kilitli ev');
    expect(await ayse.kilitAl('mulk', m.id!), isNull);
    expect(await veli.kilitAl('mulk', m.id!), 'Örnek Ayşe');
    await bekle(() => ana.kilitSahibi('mulk', m.id) == 'Örnek Ayşe', 'yönetici kimin düzenlediğini görür');
    await ayse.kilitBirak('mulk', m.id!);
    expect(await veli.kilitAl('mulk', m.id!), isNull);
    await veli.kilitBirak('mulk', m.id!);
  });

  test('kim ne yaptı: fiyatı kimin neye çevirdiği geçmişte ve ofis günlüğünde durur', () async {
    await ortakMulk('Fiyatlı ev');
    final onda = ayseS.mulkler.firstWhere((x) => x.baslik == 'Fiyatlı ev');
    await ayseS.saveMulk(onda..fiyat = 4500000);
    await bekle(() => anaS.mulkler.firstWhere((x) => x.baslik == 'Fiyatlı ev').fiyat == 4500000, 'fiyat geçer');
    bool uyar(AgOlay o) => o.kim == 'ayse' && o.kayit == onda.id && o.fark.containsKey('fiyat');
    final g = (await ana.gecmis('mulk', onda.id!))!.firstWhere(uyar);
    expect(g.fark['fiyat'], [5000000, 4500000]);
    expect((await ana.gunluk(DateTime.now()))!.any(uyar), isTrue);
    expect(await ayse.gunluk(DateTime.now()), isNull, reason: 'günlüğü yalnızca yönetici görür');
  });

  testWidgets('aynı telefonla ikinci müşteri: kimin müşterisi olduğu sorulur, vazgeçince kaydedilmez', (t) async {
    final k = GlobalKey();
    await t.pumpWidget(MaterialApp(home: Scaffold(key: k)));
    ana.baglam = () => k.currentContext;
    await t.runAsync(() async {
      await ayseS.saveMusteri(Musteri(ad: 'Örnek Müşteri', telefon: '0500 000 00 01'));
      await bekle(() => anaS.musteriler.any((m) => m.ad == 'Örnek Müşteri'), 'müşteri geçer');
    });
    Object? hata;
    var bitti = false;
    await t.runAsync(() async {
      unawaited(() async {
        try {
          await anaS.saveMusteri(Musteri(ad: 'İkinci kayıt', telefon: '+90 500 000 00 01'));
        } catch (e) {
          hata = e;
        }
        bitti = true;
      }());
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Örnek Ayşe'), findsWidgets);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      for (var i = 0; i < 50 && !bitti; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    expect(hata, isA<IslemIptal>());
    expect(anaS.musteriler.where((m) => m.ad == 'İkinci kayıt'), isEmpty);
    ana.baglam = null;
  });

  test('ana makine kapanınca danışman çalışmaya devam eder, açılınca değişiklik gider', () async {
    await ana.durdur();
    await bekle(() => !veli.bagli, 'çevrimdışı olur');
    await veliS.saveMusteri(Musteri(ad: 'Çevrimdışı kayıt'));
    expect(veli.bekleyen, greaterThan(0));
    await ana.baslat(anaS);
    await bekle(() => anaS.musteriler.any((m) => m.ad == 'Çevrimdışı kayıt'), 'açılınca gelir');
    await bekle(() => veli.bekleyen == 0, 'bekleyen kalmaz');
  });
}
