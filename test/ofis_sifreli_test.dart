// Ofis ağı: iki gerçek program (ana ve bağlı) yalnızca şifreli ve güvenlik kodu tutunca konuşur.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/ag/ag_ui.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState anaS, bagliS;
  late AgMotor ana, bagli;

  Future<(AppState, AgMotor)> ac(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, '$ad.db')));
    await s.load();
    await s.setPro(true);
    final m = AgMotor()..kokKlasor = Directory(p.join(kok.path, ad));
    await m.hazirla(s);
    return (s, m);
  }

  Future<void> bekle(bool Function() f) async {
    for (var i = 0; i < 100 && !f(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(f(), isTrue);
  }

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('ofis_sifreli_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    (anaS, ana) = await ac('ana');
    (bagliS, bagli) = await ac('bagli');
    await anaS.setAyar('giris_kullanici', 'patron');
    await anaS.setAyar('ag_port', '0');
    await ana.anaKur();
    expect(await ana.kullaniciEkle('ornek', 'Örnek Danışman', 'GIZLI-SIFRE', 'yonetici'), isNull);
  });

  tearDown(() async {
    await bagli.sifirla();
    await Future<void>.delayed(const Duration(milliseconds: 300)); // ana, kopan bağlantıyı işlesin
    await ana.sifirla();
    await bagliS.db.db.close();
    await anaS.db.db.close();
    await kok.delete(recursive: true);
  });

  String adres() => '127.0.0.1:${ana.sunucu!.port}';

  test('kod tutunca bağlanır, kayıtlar iki yöne gider, aradan dinleyen okuyamaz', () async {
    final dinlenen = <int>[];
    final ara = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    ara.listen((a) async {
      final b = await Socket.connect('127.0.0.1', ana.sunucu!.port);
      a.listen((d) { dinlenen.addAll(d); b.add(d); }, onDone: b.destroy, onError: (_) => b.destroy());
      b.listen((d) { dinlenen.addAll(d); a.add(d); }, onDone: a.destroy, onError: (_) => a.destroy());
    });
    await anaS.saveMusteri(Musteri(ad: 'ANADAKI-MUSTERI'));
    final iz = (await TelSertifika.izAl('127.0.0.1:${ara.port}'))!;
    expect(TelSertifika.kod(iz), ana.guvenlikKodu);
    expect(ana.guvenlikKodu, matches(RegExp(r'^([0-9A-HJKMNP-TV-Z]{4}-){3}[0-9A-HJKMNP-TV-Z]{4}$')));
    expect(await bagli.baglan('127.0.0.1:${ara.port}', 'ornek', 'GIZLI-SIFRE', iz: iz), isNull);
    await bekle(() => bagli.bagli && bagliS.musteriler.length == 1);
    await bagliS.saveMusteri(Musteri(ad: 'BAGLIDAKI-MUSTERI'));
    await bekle(() => anaS.musteriler.length == 2);
    expect(ana.kisiler.map((k) => k.kullanici), contains('ornek')); // canlı bağlantı da açık
    final metin = latin1.decode(dinlenen);
    expect(dinlenen.length, greaterThan(2000));
    for (final gizli in ['GIZLI-SIFRE', 'MUSTERI', bagliS.ayar['ag_token']!, '/giris', '/esitle', '/canli']) {
      expect(metin.contains(gizli), isFalse, reason: gizli);
    }
    await ara.close();
  });

  test('kimliği tutmayan bilgisayara şifre gitmez, hiçbir şey silinmez', () async {
    await bagliS.saveMusteri(Musteri(ad: 'Yerel'));
    expect(await bagli.baglan(adres(), 'ornek', 'GIZLI-SIFRE', iz: TelSertifika.uret().iz), 'ulasilamadi');
    expect(await bagli.baglan(adres(), 'ornek', 'GIZLI-SIFRE', iz: ''), 'ulasilamadi');
    expect(bagliS.musteriler, hasLength(1));
    expect(bagliS.ayar['ag_mod'], isNot('bagli'));
    expect(await anaS.db.db.query('ag_oturum'), isEmpty);
  });

  test('ana bilgisayar yeniden açılınca kod aynı kalır, oturum düşmez', () async {
    final kod = ana.guvenlikKodu;
    expect(await bagli.baglan(adres(), 'ornek', 'GIZLI-SIFRE', iz: ana.sunucu!.kimlik.iz), isNull);
    await ana.baslat(anaS);
    expect(ana.guvenlikKodu, kod);
    expect(await anaS.db.db.query('ag_oturum'), hasLength(1));
  });

  test('şifresiz sürümden güncelleme: ana eski oturumları kapatır, bağlı olan kod onayı bekler', () async {
    expect(await bagli.baglan(adres(), 'ornek', 'GIZLI-SIFRE', iz: ana.sunucu!.kimlik.iz), isNull);
    await bekle(() => bagli.bagli);
    await bagliS.saveMusteri(Musteri(ad: 'Bekleyen'));
    await bagli.durdur();
    for (final k in ['ag_sertifika', 'ag_ozel_anahtar']) {
      await anaS.setAyar(k, '');
    }
    await ana.baslat(anaS);
    expect(await anaS.db.db.query('ag_oturum'), isEmpty);
    await bagliS.setAyar('ag_ana_iz', '');
    await bagliS.setAyar('ag_ana_adres', adres());
    await bagli.baslat(bagliS);
    await bekle(() => bagli.hata == 'oturum');
    expect(bagli.kodGerekli, isTrue);
    expect(bagli.bagli, isFalse);
    expect(await bagli.yenidenGiris('GIZLI-SIFRE', iz: ana.sunucu!.kimlik.iz), isNull);
    await bekle(() => bagli.bagli);
    expect(bagliS.musteriler.map((m) => m.ad), contains('Bekleyen'));
    await bekle(() => anaS.musteriler.any((m) => m.ad == 'Bekleyen'));
  });

  testWidgets('kod penceresi ana ekrandaki kodu gösterir; vazgeçince kimlik onaylanmaz', (w) async {
    String? sonuc = 'yok';
    late BuildContext c;
    await w.pumpWidget(MaterialApp(home: Builder(builder: (x) {
      c = x;
      return const SizedBox();
    })));
    for (final (dugme, beklenen) in [('giris.geri', ''), ('ag.kod_ayni', ana.sunucu!.kimlik.iz)]) {
      await w.runAsync(() async {
        unawaited(guvenlikKoduOnayi(c, adres()).then((v) => sonuc = v));
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await w.pumpAndSettle();
      expect(find.text(ana.guvenlikKodu), findsOneWidget);
      await w.tap(find.text(L.t(dugme)));
      await w.pumpAndSettle();
      await w.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(sonuc, beklenen);
    }
    expect(await w.runAsync(() => guvenlikKoduOnayi(c, '127.0.0.1:1')), isNull);
  });
}
