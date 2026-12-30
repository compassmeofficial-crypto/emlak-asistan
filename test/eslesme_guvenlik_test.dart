// Karekod anahtarı tek kullanımlık ve kısa ömürlü; onaylanan telefon kendi anahtarını alır.
// Yanlış bilgiyle eşleşme denemesi programı kilitlemez, reddedilir, sayılır ve uyarı verir.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/tel/eslesme_anahtari.dart';
import 'package:emlak_asistan/masaustu/tel/tel_sunucu.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sun = TelSunucu.ornek;
  late Directory kok;
  late AppState s;
  late DateTime simdi;

  Future<void> ac() async {
    s = AppState(await Db.open(path: p.join(kok.path, 'pc.db')));
    await s.load();
    for (final e in {'ad': 'Örnek Yönetici', 'ofis': 'Örnek Emlak', 'telefon': '0555 000 00 00', 'yetki_no': '3400001'}.entries) {
      await s.setAyar(e.key, e.value);
    }
    await sun.baslat(s);
  }

  /// 36 ve öncesinde kullanılmış bilgisayar: kimliği var, telefon kayıtları listesi yok.
  Future<void> eskiBilgisayar(Future<void> Function() kur) async {
    await ac();
    await sun.durdur();
    await s.setAyar('tel_cihazlar', '');
    await kur();
    await sun.baslat(s);
  }

  Future<void> kapat() async {
    await sun.durdur();
    await s.db.db.close();
  }

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    simdi = DateTime(2026, 12, 30, 12);
    TelSunucu.saat = () => simdi;
    sun.kilit.value = null;
    kok = await Directory.systemTemp.createTemp('eslesme_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
  });

  tearDown(() async {
    await kapat();
    TelSunucu.saat = DateTime.now;
    await kok.delete(recursive: true);
  });

  Future<(int, Map<String, dynamic>)> istek(
    String yontem,
    String yol,
    String anahtar, {
    String cihaz = 'tel-1',
    String yetki = '3400001',
    Object? json,
  }) async {
    final m = TelSabit.coz(sun.karekod)!;
    final c = TelSertifika.istemci(m['f']!);
    try {
      final r = await c.openUrl(yontem, Uri.parse('https://127.0.0.1:${m['p']}$yol'));
      r.headers
        ..set('x-tel-anahtar', anahtar)
        ..set('x-tel-yetki', yetki)
        ..set('x-tel-cihaz', cihaz);
      if (json != null) r.add(utf8.encode(jsonEncode(json)));
      final y = await r.close();
      final metin = await utf8.decodeStream(y);
      return (y.statusCode, metin.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(metin) as Map));
    } finally {
      c.close(force: true);
    }
  }

  const kisi = {'kisi': 'Örnek Yönetici', 'ofis': 'Örnek Emlak', 'tel': '0555 000 00 00', 'telefon': 'Örnek Telefon'};
  Future<(int, Map<String, dynamic>)> tanis(String anahtar, {String cihaz = 'tel-1', String yetki = '3400001', Map<String, String> fark = const {}}) =>
      istek('POST', '/tel/tanis', anahtar, cihaz: cihaz, yetki: yetki, json: {...kisi, ...fark});
  Future<int> esitle(String anahtar, {String cihaz = 'tel-1'}) async =>
      (await istek('POST', '/tel/esitle', anahtar, cihaz: cihaz, json: {'degisimler': [], ...kisi})).$1;

  /// İki taraf da onaylar. Yeni telefon kendi anahtarını, eski sürüm karekodunkini kullanır.
  Future<String> esles({String cihaz = 'tel-1', bool eskiSurum = false}) async {
    final kod = sun.anahtar;
    final (k, b) = await tanis(kod, cihaz: cihaz);
    expect(k, 200);
    final cevap = istek('POST', '/tel/esle', kod, cihaz: cihaz, json: {'talep': b['talep'], if (!eskiSurum) 'kendi': true});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    sun.talep.value!.bilgisayarKarari(true);
    final (e, j) = await cevap;
    expect(e, 200);
    return eskiSurum ? kod : j['anahtar'] as String;
  }

  group('karekod anahtarı', () {
    test('karekodla kayıtlara ulaşılmaz; onaylanan telefon kendi anahtarıyla ulaşır', () async {
      await ac();
      expect(await esitle(sun.anahtar), 401);
      final kod = sun.anahtar;
      final a = await esles();
      expect(a, isNot(kod));
      expect(a, hasLength(32));
      expect(await esitle(a), 200);
      expect(await esitle(kod), 401);
      expect(await esitle(a, cihaz: 'baska-telefon'), 401); // anahtar o telefona özel
      expect(s.ayar['tel_cihazlar'], isNot(contains(a))); // yalnızca özeti saklanır
    });

    test('tek kullanımlık: eşleşince yenilenir, eski karekod geçmez', () async {
      await ac();
      final kod = sun.anahtar, eskiQr = sun.karekod;
      var bildirildi = 0;
      void dinle() => bildirildi++;
      sun.addListener(dinle);
      await esles();
      sun.removeListener(dinle);
      expect(sun.karekod, isNot(eskiQr));
      expect(sun.eskiKarekod, contains(sun.anahtar));
      expect(bildirildi, greaterThan(0)); // ekrandaki karekod da yenilenir
      expect((await tanis(kod, cihaz: 'tel-2')).$1, 401);
      expect((await tanis(sun.anahtar, cihaz: 'tel-2')).$1, 200);
    });

    test('10 dakika sonra geçmez; başlamış istek arada yenilense de tamamlanır', () async {
      await ac();
      final kod = sun.anahtar;
      simdi = simdi.add(const Duration(minutes: 9, seconds: 59));
      final (k, b) = await tanis(kod);
      expect(k, 200);
      simdi = simdi.add(const Duration(seconds: 2));
      expect((await tanis(kod, cihaz: 'tel-2')).$1, 401);
      // Başkası, süren isteği kendi üstüne alamaz.
      expect((await istek('POST', '/tel/esle', kod, cihaz: 'tel-2', json: {'talep': b['talep']})).$1, 409);
      final cevap = istek('POST', '/tel/esle', kod, json: {'talep': b['talep'], 'kendi': true});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      sun.talep.value!.bilgisayarKarari(true);
      expect((await cevap).$1, 200);
    });

    test('bilgisayar reddederse eşleşmez', () async {
      await ac();
      final kod = sun.anahtar;
      final (_, b) = await tanis(kod);
      final cevap = istek('POST', '/tel/esle', kod, json: {'talep': b['talep'], 'kendi': true});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      sun.talep.value!.bilgisayarKarari(false);
      final (k, j) = await cevap;
      expect((k, j['anahtar']), (409, null));
      expect(await esitle(kod), 401);
    });

    test('saat geri alınırsa ömrü uzamaz', () {
      final k = EslesmeKodu(() => simdi);
      expect(k.gecerli(k.kod), isTrue);
      expect(k.gecerli(''), isFalse);
      simdi = simdi.subtract(const Duration(days: 1));
      expect(k.gecerli(k.kod), isFalse);
    });
  });

  group('eşleşmiş telefonlar', () {
    const eski = '0123456789abcdef0123456789abcdef';

    test('güncellemeden önce eşleşen telefon sabit anahtarla sürer, başkası o anahtarla giremez', () async {
      await eskiBilgisayar(() async {
        await s.setAyar('tel_anahtar', eski);
        await s.db.db.insert('tel_durum', {'cihaz': 'tel-1', 'uuid': 'u', 'ozet': 'o'});
      });
      expect(sun.anahtar, isNot(eski));
      // Eski telefon sürümü bilgisayarı özetinden tanır.
      expect((await istek('GET', '/tel/durum', '')).$2['ozet'], TelSabit.anahtarOzeti(eski));
      expect(await esitle(eski), 200);
      expect((await istek('GET', '/tel/durum', '')).$2['ozet'], TelSabit.anahtarOzeti(eski));
      expect(await esitle(eski, cihaz: 'yabanci'), 401);
      expect((await tanis(eski, cihaz: 'yabanci')).$1, 401);
      // Başka telefon eşleşince ve karekod yenilenince de sürer.
      await esles(cihaz: 'tel-2');
      expect(await esitle(eski), 200);
    });

    test('hiç kaydı olmadan eşleşmiş telefon da sürer, yalnızca ilk gelen', () async {
      await eskiBilgisayar(() async {
        await s.setAyar('tel_anahtar', eski);
        await s.setAyar('tel_son', '2026-12-29T10:00:00');
      });
      expect(await esitle(eski), 200);
      expect(await esitle(eski, cihaz: 'yabanci'), 401);
      expect(await esitle(eski), 200);
    });

    test('program yeniden açılınca telefon bağlı kalır, karekod değişir', () async {
      await ac();
      final a = await esles();
      final kod = sun.anahtar;
      await kapat();
      await ac();
      expect(await esitle(a), 200);
      expect(sun.anahtar, isNot(kod));
    });

    test('eski telefon sürümü de eşleşir; okuttuğu anahtar yalnızca kendisinde geçer', () async {
      await ac();
      final kod = await esles(eskiSurum: true);
      expect(await esitle(kod), 200);
      expect((await istek('GET', '/tel/durum', '')).$2['ozet'], TelSabit.anahtarOzeti(kod));
      expect(await esitle(kod, cihaz: 'yabanci'), 401);
      expect((await tanis(kod, cihaz: 'yabanci')).$1, 401);
    });

    test('yeniden eşleşmede cevap kaybolursa önceki anahtar geçer, yenisi kullanılınca biter', () async {
      await ac();
      final a = await esles();
      final b = await esles();
      expect(await esitle(a), 200);
      expect(await esitle(b), 200);
      expect(await esitle(a), 401);
    });

    test('ofise katılma ya da yedekten dönme anahtarı değiştirince hepsi yeniden eşleşir', () async {
      await ac();
      final a = await esles();
      await s.setAyar('tel_anahtar', TelEsitleyici.yeniUuid());
      expect(await esitle(a), 401);
    });
  });

  group('yanlış bilgi', () {
    test('program kilitlenmez, deneme reddedilir ve uyarı çıkar', () async {
      await ac();
      for (final (fark, yetki) in [
        ({'kisi': 'Başka Biri'}, '3400001'),
        ({'ofis': 'Başka Ofis'}, '3400001'),
        ({'tel': '0555 111 11 11'}, '3400001'),
        (<String, String>{}, '9999999'),
      ]) {
        sun.yanlisDeneme.value = null;
        expect((await tanis(sun.anahtar, fark: fark, yetki: yetki)).$1, 403);
        expect(sun.kilit.value, isNull);
        expect(sun.talep.value, isNull);
        expect(sun.yanlisDeneme.value!.telefon, 'Örnek Telefon');
        expect(sun.yanlisDeneme.value!.durdu, isFalse);
      }
    });

    test('5 yanlışta eşleştirme 5 dakika durur, karekod yenilenir, eşleşmiş telefon etkilenmez', () async {
      await ac();
      final a = await esles(cihaz: 'bagli');
      final kod = sun.anahtar;
      for (var i = 1; i <= DenemeSiniri.azami; i++) {
        expect((await tanis(kod, cihaz: 'tel-$i', fark: {'kisi': 'Yanlış $i'})).$1, 403);
      }
      expect(sun.yanlisDeneme.value!.durdu, isTrue);
      expect((await tanis(kod)).$1, 401);
      final (k, j) = await tanis(sun.anahtar); // doğru bilgiyle bile beklenir
      expect((k, j['hata']), (429, 'bekle'));
      expect(j['saniye'], inInclusiveRange(1, 301));
      expect(await esitle(a, cihaz: 'bagli'), 200);
      expect(sun.kilit.value, isNull);
      simdi = simdi.add(const Duration(minutes: 5, seconds: 1));
      expect((await tanis(sun.anahtar)).$1, 200);
    });

    test('karekodu bilmeyen biri eşleştirmeyi durduramaz ve uyarı çıkaramaz', () async {
      await ac();
      for (var i = 0; i < 10; i++) {
        expect((await tanis('f' * 32, fark: {'kisi': 'x'})).$1, 401);
      }
      expect(sun.yanlisDeneme.value, isNull);
      expect((await tanis(sun.anahtar)).$1, 200);
    });

    test('aralıklı yanlışlar birikmez', () {
      final d = DenemeSiniri(() => simdi);
      for (var i = 0; i < 12; i++) {
        expect(d.yanlis(), isFalse);
        simdi = simdi.add(const Duration(minutes: 4));
      }
      expect(d.kalan, isNull);
    });
  });
}
