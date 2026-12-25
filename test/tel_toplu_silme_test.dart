// Bilgisayardan toplu silme gelirse telefon kullanıcıya sormadan hiçbir kaydı silmez.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/main.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/services/billing.dart';
import 'package:emlak_asistan/tel/eslestir_ekrani.dart';
import 'package:emlak_asistan/tel/silme_onayi.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const anahtar = '0123456789abcdef0123456789abcdef';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late AppState tel, pc;
  late TelEsitleyici pcE;
  late HttpServer sunucu;
  late TelSertifika kimlik;
  final t = TelIstemci.ornek;

  Future<AppState> ac(String ad) async {
    final s = AppState(await Db.open(path: p.join(kok.path, ad)));
    await s.load();
    await s.setPro(true);
    return s;
  }

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('toplu_silme_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
    tel = await ac('tel.db');
    pc = await ac('pc.db');
    pcE = TelEsitleyici(pc.db);
    await pcE.kur();
    // Bilgisayardaki eşitleme sunucusunun yaptığı iş (tel_sunucu.dart _esitle).
    kimlik = TelSertifika.uret();
    sunucu = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, kimlik.sunucu());
    sunucu.listen((r) async {
      final govde = await utf8.decodeStream(r);
      final j = govde.isEmpty ? <String, dynamic>{} : jsonDecode(govde) as Map<String, dynamic>;
      Object yanit = {'ozet': TelSabit.anahtarOzeti(anahtar)};
      if (r.uri.path == '/tel/esitle') {
        final gelen = [for (final x in j['degisimler'] as List) TelDegisim.fromJson(Map<String, dynamic>.from(x as Map))];
        final (uygula, gonder) = TelEsitleyici.coz(gelen, await pcE.bekleyenler('tel'));
        await pcE.uygula('tel', uygula);
        yanit = {'degisimler': [for (final d in gonder) d.toJson()], 'eksik': <String>[]};
      } else if (r.uri.path == '/tel/onay') {
        await pcE.onayla('tel', [for (final x in j['onay'] as List) (uuid: x['uuid'] as String, ozet: x['ozet'] as String)]);
      }
      r.response.write(jsonEncode(yanit));
      await r.response.close();
    });
    for (var i = 0; i < 4; i++) {
      await tel.saveMusteri(Musteri(ad: 'Örnek $i'));
      await tel.saveMulk(Mulk(baslik: 'Daire $i'));
    }
    await tel.saveTalep(Talep(musteriId: tel.musteriler.first.id!));
    await tel.saveRandevu(Randevu(baslangic: DateTime(2027)));
    await tel.setAyar('tel_pc_adres', '127.0.0.1:${sunucu.port}');
    await t.baslat(tel);
    await tel.setAyar('tel_pc_iz', kimlik.iz);
    await tel.setAyar('tel_pc_anahtar', anahtar);
    await t.esitle();
    await pc.load();
  });

  tearDown(() async {
    await t.kaldir();
    t.dinlemeyiBirak();
    await sunucu.close(force: true);
    await tel.db.db.close();
    await pc.db.db.close();
    await kok.delete(recursive: true);
  });

  test('şifresiz dönemden kalan eşleşme hiçbir şey göndermez, karekodu yeniden ister', () async {
    var istek = 0;
    final eski = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    eski.listen((s) { istek++; s.destroy(); });
    await tel.setAyar('tel_pc_iz', '');
    await tel.setAyar('tel_pc_adres', '127.0.0.1:${eski.port}');
    expect(t.yenilenmeli, isTrue);
    await t.esitle();
    expect(istek, 0);
    // Eski programın karekodu: bilgisayara hiç bağlanılmaz.
    final (hata, _) = await t.tanis('compasspro://eslestir?k=$anahtar&c=pc&a=127.0.0.1&p=${eski.port}');
    expect(hata, 'sifresiz');
    expect(istek, 0);
    await eski.close();
  });

  testWidgets('yenileme kartı görünür, eşleşme ekranı taşmaz', (w) async {
    await w.runAsync(() => tel.setAyar('tel_pc_iz', ''));
    await w.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AppState>.value(value: tel), ChangeNotifierProvider<TelIstemci>.value(value: t)],
      child: const MaterialApp(home: EslestirEkrani()),
    ));
    await w.pump();
    expect(find.text(L.t('tel.sifreli_yenile')), findsOneWidget);
    expect(find.text(L.t('tel.tekrar_tarat')), findsOneWidget);
  });

  (int, int, int, int) sayi(AppState s) => (s.musteriler.length, s.mulkler.length, s.talepler.length, s.randevular.length);

  Future<void> pcBosalt() async {
    for (final x in TelEsitleyici.tablolar) {
      await pc.db.db.delete(x);
    }
  }

  test('ilk eşitleme çalışır, tek kayıt silinince sorulmaz', () async {
    expect(sayi(pc), (4, 4, 1, 1));
    await pc.deleteMusteri(pc.musteriler.last.id!);
    await t.esitle();
    expect(t.silmeOnayi, isNull);
    expect(tel.musteriler, hasLength(3));
  });

  test('bilgisayar boşalınca telefon sormadan silmez, sorarken eşitleme de durur', () async {
    await pcBosalt();
    await t.esitle();
    expect((t.silmeOnayi!.musteri, t.silmeOnayi!.mulk, t.silmeOnayi!.randevu), (4, 4, 1));
    await t.esitle();
    await tel.load();
    expect(sayi(tel), (4, 4, 1, 1));
  });

  test('"kalsın": kayıtlar durur, eşleşme kalkar; yeniden eşleşince eski silme geçerli olmaz', () async {
    await pcBosalt();
    await t.esitle();
    await t.silmeyiReddet();
    await tel.load();
    expect(sayi(tel), (4, 4, 1, 1));
    expect(t.eslesti, isFalse);
    expect(t.silmeOnayi, isNull);

    await tel.setAyar('tel_pc_adres', '127.0.0.1:${sunucu.port}');
    await tel.setAyar('tel_pc_iz', kimlik.iz);
    await tel.setAyar('tel_pc_anahtar', anahtar);
    await t.esitle();
    await tel.load();
    await pc.load();
    expect(t.silmeOnayi, isNull);
    expect(sayi(tel), (4, 4, 1, 1));
    expect(sayi(pc), (4, 4, 1, 1));
  });

  test('"telefondan da sil": yalnızca o silme uygulanır, onay sonraki silmeye taşınmaz', () async {
    await pcBosalt();
    await t.esitle();
    await t.silmeyiOnayla();
    await tel.load();
    expect(sayi(tel), (0, 0, 0, 0));
    for (var i = 0; i < 6; i++) {
      await tel.saveMusteri(Musteri(ad: 'Yeni $i'));
    }
    await t.esitle();
    await pcBosalt();
    await t.esitle();
    expect(t.silmeOnayi!.musteri, 6);
    await tel.load();
    expect(tel.musteriler, hasLength(6));
  });

  test('son randevu tek başına silinince sorulmaz ama 24 saatlik toplamda sayılır', () async {
    for (var i = 0; i < 20; i++) {
      await tel.saveMusteri(Musteri(ad: 'Çok $i'));
    }
    await t.esitle();
    await pc.load();
    await pc.deleteRandevu(pc.randevular.single.id!);
    await t.esitle();
    expect(t.silmeOnayi, isNull);
    await tel.load();
    expect(tel.randevular, isEmpty);
    for (var i = 0; i < 3; i++) {
      await pc.deleteMusteri(pc.musteriler.last.id!);
    }
    await t.esitle();
    expect(t.silmeOnayi, isNull);
    await pc.deleteMusteri(pc.musteriler.last.id!);
    await t.esitle();
    expect(t.silmeOnayi!.musteri, 1);
  });

  for (final tur in ['musteri', 'mulk', 'randevu']) {
    test('telefondaki son kayıt ($tur) silinecekse sorulur', () async {
      for (final x in TelEsitleyici.tablolar) {
        await tel.db.db.delete(x);
      }
      await tel.load();
      if (tur == 'musteri') await tel.saveMusteri(Musteri(ad: 'Tek'));
      if (tur == 'mulk') await tel.saveMulk(Mulk(baslik: 'Tek'));
      if (tur == 'randevu') await tel.saveRandevu(Randevu(baslangic: DateTime(2027)));
      await t.esitle();
      expect(await pc.db.db.query(tur), hasLength(1));
      await pcBosalt();
      await t.esitle();
      expect(t.silmeOnayi!.toplam, 1);
      expect(await tel.db.db.query(tur), hasLength(1));
    });
  }

  for (final tur in ['musteri', 'mulk']) {
    test('başka kayıtlar dursa da son $tur silinecekse sorulur', () async {
      final ilk = (await tel.db.db.query(tur)).first['id'];
      await tel.db.db.delete('talep');
      await tel.db.db.delete(tur, where: 'id <> ?', whereArgs: [ilk]);
      await tel.load();
      await t.esitle();
      await pc.db.db.delete(tur);
      await t.esitle();
      expect(t.silmeOnayi!.toplam, 1);
    });
  }

  Future<void> cogalt() async {
    for (var i = 0; i < 20; i++) {
      await tel.saveMusteri(Musteri(ad: 'Çok $i'));
    }
    await t.esitle();
    await pc.load();
  }

  test('türlere dağılmış 5 silme toplamda sayılır', () async {
    await cogalt();
    for (var i = 0; i < 3; i++) {
      await pc.deleteMusteri(pc.musteriler.last.id!);
    }
    for (var i = 0; i < 2; i++) {
      await pc.deleteMulk(pc.mulkler.last.id!);
    }
    await t.esitle();
    expect((t.silmeOnayi!.musteri, t.silmeOnayi!.mulk), (3, 2));
  });

  test('parça parça silme 24 saatte 5 olunca sorulur; eski silmeler sayılmaz', () async {
    await cogalt();
    for (var i = 0; i < 4; i++) {
      await pc.deleteMusteri(pc.musteriler.last.id!);
      await t.esitle();
      expect(t.silmeOnayi, isNull, reason: '${i + 1}. silme');
    }
    // Dördü de bir günden eski olsaydı yenisi sorulmazdı.
    final dun = DateTime.now().subtract(const Duration(hours: 25)).millisecondsSinceEpoch;
    final kayitli = tel.ayar['tel_silinen']!;
    expect(kayitli.split(','), hasLength(4));
    await tel.setAyar('tel_silinen', List.filled(4, dun).join(','));
    await pc.deleteMusteri(pc.musteriler.last.id!);
    await t.esitle();
    expect(t.silmeOnayi, isNull);
    await tel.setAyar('tel_silinen', kayitli);
    await pc.deleteMusteri(pc.musteriler.last.id!);
    await t.esitle();
    expect(t.silmeOnayi!.musteri, 1);
    await t.silmeyiOnayla();
    await tel.load();
    expect(tel.musteriler, hasLength(18));
    // Onaydan sonra sayaç sıfırlanır: sıradaki tek silme sorulmaz.
    await pc.deleteMusteri(pc.musteriler.last.id!);
    await t.esitle();
    expect(t.silmeOnayi, isNull);
  });

  test('"kalsın": talep, not, hatırlatıcı, değerleme, emsal ve kira da aynen durur', () async {
    final m = tel.musteriler.first.id!, ev = tel.mulkler.first.id!;
    await tel.addAktivite(Aktivite(musteriId: m, tur: 'not', not: 'Önemli not'));
    await tel.saveHatirlatici(Hatirlatici(musteriId: m, zaman: DateTime(2027), metin: 'Ara'));
    for (final x in ['degerleme', 'emsal', 'kira']) {
      await _ornekSatir(tel.db.db, x, {'mulk_id': ev, if (x == 'kira') 'musteri_id': m});
    }
    Future<Map<String, Object>> hepsi() async => {for (final x in TelEsitleyici.tablolar) x: await tel.db.db.query(x)};
    final once = await hepsi();
    expect(once.values.every((x) => (x as List).isNotEmpty), isTrue);
    await t.esitle();
    await pcBosalt();
    await t.esitle();
    await t.silmeyiReddet();
    expect(await hepsi(), once);
    // Yeniden eşleşince bağlı kayıtlar bilgisayara da geri döner.
    await tel.setAyar('tel_pc_adres', '127.0.0.1:${sunucu.port}');
    await tel.setAyar('tel_pc_iz', kimlik.iz);
    await tel.setAyar('tel_pc_anahtar', anahtar);
    await t.esitle();
    expect(await hepsi(), once);
    for (final x in TelEsitleyici.tablolar) {
      expect(await pc.db.db.query(x), hasLength((once[x]! as List).length), reason: x);
    }
  });

  test('silme bekletilirken gelen diğer değişiklikler de kaybolmaz', () async {
    await pcBosalt();
    await pc.load();
    await pc.saveMusteri(Musteri(ad: 'Ofisten gelen'));
    await t.esitle();
    expect(t.silmeOnayi, isNotNull);
    await tel.load();
    expect(tel.musteriler, hasLength(4));
    await t.silmeyiOnayla();
    await tel.load();
    expect(tel.musteriler.map((m) => m.ad), ['Ofisten gelen']);
  });

  testWidgets('soru penceresi sayıları gösterir, geri tuşuyla kapanmaz', (w) async {
    t.silmeOnayi = const TopluSilme(musteri: 12, mulk: 7, randevu: 3);
    await w.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () => topluSilmeSorusu(c, t), child: const Text('ac'))),
    ));
    await w.tap(find.text('ac'));
    await w.pumpAndSettle();
    expect(find.text(L.t('tel.silme_metin', {'c': 12, 'm': 7, 'r': 3})), findsOneWidget);
    await w.binding.handlePopRoute();
    await w.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    t.silmeOnayi = null;
  });

  testWidgets('soru ana ekran açılmadan gelmişse açılınca sorulur', (w) async {
    t.silmeOnayi = const TopluSilme(musteri: 4, mulk: 4, randevu: 1);
    await w.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<AppState>.value(value: tel),
      ChangeNotifierProvider<BillingService>.value(value: BillingService(onProChanged: tel.setPro)),
      ChangeNotifierProvider<TelIstemci>.value(value: t),
    ], child: const EmlakApp(acilis: false)));
    await w.pump();
    await w.pump(const Duration(milliseconds: 500));
    expect(find.text(L.t('tel.silme_baslik')), findsOneWidget);
    t.silmeOnayi = null;
    await w.pumpWidget(const SizedBox());
    await w.pump(const Duration(seconds: 5));
  });
}

/// Zorunlu sütunları doldurulmuş örnek satır ekler.
Future<void> _ornekSatir(Database d, String tablo, Map<String, Object?> bag) async {
  final satir = <String, Object?>{...bag};
  for (final c in await d.rawQuery('PRAGMA table_info($tablo)')) {
    final ad = c['name'] as String;
    if (ad == 'id' || satir.containsKey(ad) || c['notnull'] != 1 || c['dflt_value'] != null) continue;
    satir[ad] = '${c['type']}'.contains('TEXT') ? '2026-01-01T00:00:00' : 1;
  }
  await d.insert(tablo, satir);
}
