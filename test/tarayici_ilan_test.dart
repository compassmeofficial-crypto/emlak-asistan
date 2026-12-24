import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/masaustu/asistan/asistan_aletler.dart';
import 'package:emlak_asistan/masaustu/asistan/ilan_cek.dart';
import 'package:emlak_asistan/masaustu/asistan/webden_ekle.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/portfolio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Uydurma ilan sayfalarında [ilanSayfaBetigi] Chrome'da çalıştırılarak alınan çıktılar.
Map<String, dynamic> get sayfa => jsonDecode(r'''{
 "metin": "Destek\n\nDetaylı Arama\n\nÜcretsiz* İlan Ver\n\nKiralık\n\nYalıkavak'ta Deniz Manzaralı Lüks 3+1 Daire\n12.500.000 TL\n\nMuğla / Bodrum / Yalıkavak Mh.\n\nİlan No 1234567890\nEmlak Tipi Satılık Daire\nm² (Brüt) 145\nm² (Net) 120\nOda Sayısı 3+1\nBina Yaşı 5-10 arası\nBulunduğu Kat 2\nKat Sayısı 3\nAsansör Var\nMehmet Örnek\n\nÖrnek Emlak\n\nCep\n\n0 (532) 000 11 22\n\nİş 0 (252) 000 33 44\n\nDeniz manzaralı, yazlık kiralık olarak da uygun.\nBilgi için 0532 000 11 22 arayın.\nBenzer İlanlar\n\nKiralık Villa 90.000 TL",
 "baslik": "Yalıkavak'ta Deniz Manzaralı Lüks 3+1 Daire - Satılık Daire İlanları 1234567890",
 "h1": "Yalıkavak'ta Deniz Manzaralı Lüks 3+1 Daire",
 "adres": "https://www.sahibinden.com/ilan/1234567890/detay",
 "no": "1234567890",
 "resimler": [
  {
   "u": "https://i0.shbdn.com/photos/56/78/90/x5_1234567890aaa.jpg",
   "w": 0,
   "g": true
  },
  {
   "u": "https://i0.shbdn.com/photos/56/78/90/thmb_1234567890aaa.jpg",
   "w": 0,
   "g": false
  },
  {
   "u": "https://i0.shbdn.com/photos/56/78/90/thmb_1234567890bbb.jpg",
   "w": 0,
   "g": false
  },
  {
   "u": "https://i0.shbdn.com/photos/56/78/90/thmb_1234567890ccc.jpg",
   "w": 0,
   "g": false
  }
 ],
 "videolar": [
  "https://i0.shbdn.com/videos/1234567890.mp4"
 ],
 "satici": "Mehmet Örnek\n\nÖrnek Emlak\n\nCep\n\n0 (532) 000 11 22\n\nİş 0 (252) 000 33 44",
 "saticiAd": "Mehmet Örnek",
 "aciklama": "Deniz manzaralı, yazlık kiralık olarak da uygun.\nBilgi için 0532 000 11 22 arayın.",
 "teller": [],
 "enlem": "37.1042",
 "boylam": "27.2915",
 "tarayici": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) HeadlessChrome/158.0.0.0 Safari/537.36"
}''') as Map<String, dynamic>;
Map<String, dynamic> get genel => jsonDecode(r'''{
 "metin": "Gümbet Satılık Havuzlu Villa\n\n25.000.000 TL\n\nMuğla / Bodrum / Gümbet\n\n220 m²\n\nAyşe Deneme",
 "baslik": "Gümbet Satılık Havuzlu Villa | Site",
 "h1": "Gümbet Satılık Havuzlu Villa",
 "adres": "https://www.ornek.com/villa",
 "no": "",
 "resimler": [
  {
   "u": "https://cdn.x.com/a-1200.jpg",
   "w": 1200,
   "g": true
  },
  {
   "u": "https://cdn.x.com/b.webp",
   "w": 0,
   "g": true
  },
  {
   "u": "https://x.com/reklam.jpg",
   "w": 0,
   "g": false
  }
 ],
 "satici": "Ayşe Deneme",
 "saticiAd": "Ayşe Deneme",
 "aciklama": "",
 "teller": [],
 "enlem": "",
 "boylam": "",
 "tarayici": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) HeadlessChrome/158.0.0.0 Safari/537.36"
}''') as Map<String, dynamic>;

/// Önce robot kontrolü, sonra ilan gösteren sahte sayfa.
class _SahteSayfa implements IlanSayfasi {
  _SahteSayfa(this.ilan);
  final Map<String, dynamic> ilan;
  Uri? acilan;
  int bakis = 0;
  bool kapandi = false;
  @override
  Future<void> ac(Uri u) async => acilan = u;
  @override
  Future<Map<String, dynamic>?> oku() async => ++bakis < 3 ? {'metin': 'Robot olmadığınızı doğrulayın'} : ilan;
  @override
  Widget gorunum() => const Text('SAYFA');
  @override
  Future<void> kapat() async => kapandi = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  setUpAll(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    kok = await Directory.systemTemp.createTemp('ilan');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (c) async => kok.path,
    );
  });

  test('ilan sayfası: alanlar, konum, resimler ve satıcı', () {
    final a = ilanAktarimi(sayfa)!;
    final m = a.mulk;
    expect(m.baslik, "Yalıkavak'ta Deniz Manzaralı Lüks 3+1 Daire");
    expect((m.islem, m.tur, m.fiyat), ('satilik', 'daire', 12500000));
    expect((m.il, m.ilce, m.mahalle), ('Muğla', 'Bodrum', 'Yalıkavak'));
    expect((m.m2, m.oda, m.kat, m.toplamKat, a.yasVar), (145, 3, 2, 3, true));
    expect((m.enlem, m.boylam), (37.1042, 27.2915));
    // Küçük resimlerin büyüğü denenir, aynı resim iki kez alınmaz, benzer ilanlarınki alınmaz.
    expect([for (final r in a.resimler) r.first.split('/').last], ['x5_1234567890aaa.jpg', 'x5_1234567890bbb.jpg', 'x5_1234567890ccc.jpg']);
    expect((a.satici!.ad, a.satici!.telefon, a.satici!.tur), ('Mehmet Örnek', '0532 000 11 22', 'satici'));
    expect(a.satici!.kaynak, 'sahibinden.com');
  });

  test('satıcının telefonu müşteriye giden mülk notlarına yazılmaz', () {
    final n = ilanAktarimi(sayfa)!.mulk.notlar;
    expect(n, contains('Deniz manzaralı'));
    expect(n, isNot(contains('0532')));
  });

  test('başka site: galeri resimleri alınır, reklam alınmaz; yaş yoksa boş', () {
    final a = ilanAktarimi(genel)!;
    expect([for (final r in a.resimler) r.first], ['https://cdn.x.com/a-1200.jpg', 'https://cdn.x.com/b.webp']);
    expect((a.satici!.ad, a.yasVar, a.mulk.tur), ('Ayşe Deneme', false, 'villa'));
  });

  test('sekme başlığı tutmasa da site menüsü başlık sanılmaz', () {
    final a = ilanAktarimi({'metin': 'sahibinden.com anasayfasına dön\nDetaylı Arama\nGümbet merkezde satılık daire\n5.000.000 TL'})!;
    expect(a.mulk.baslik, 'Gümbet merkezde satılık daire');
  });

  test('sekme başlığı farklıysa ana başlık alınır, logo yazısı alınmaz', () {
    final a = ilanAktarimi({
      'metin': 'sahibinden.com anasayfasına dön\nÖRNEK KOLEJ KARŞISINDA SATILIK 3+1\n5.700.000 TL',
      'baslik': 'Emlak ilanları',
      'h1': 'sahibinden.com anasayfasına dön\nÖRNEK KOLEJ KARŞISINDA SATILIK 3+1',
    })!;
    expect(a.mulk.baslik, 'ÖRNEK KOLEJ KARŞISINDA SATILIK 3+1');
  });

  test('ilan olmayan sayfa null döner', () {
    expect(ilanAktarimi({'metin': 'Bugün hava çok güzel, herkese günaydın'}), isNull);
  });

  test('resimler iner; büyüğü yoksa küçüğü, resim değilse atlanır', () async {
    final jpg = [0xFF, 0xD8, ...List.filled(40, 1)];
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    srv.listen((r) {
      switch (r.uri.path) {
        case '/a.jpg' || '/kucuk.jpg':
          r.response.add(jpg);
        case '/html.jpg':
          r.response.write('<html>robot musun, uzun bir yazi</html>');
        default:
          r.response.statusCode = 404;
      }
      r.response.close();
    });
    String u(String y) => 'http://127.0.0.1:${srv.port}/$y';
    final adlar = await ilanResimleriniIndir(IlanAktarimi(Mulk(), resimler: [[u('a.jpg')], [u('buyuk.jpg'), u('kucuk.jpg')], [u('html.jpg')]]));
    expect(adlar, hasLength(2));
    for (final a in adlar) {
      expect(await (await FotoDeposu.dosya(a)).readAsBytes(), jpg);
    }
    await srv.close(force: true);
  });

  for (final kayitli in [false, true]) {
    testWidgets('kaydedince satıcı mülkün sahibi olur (önceden kayıtlı: $kayitli)', (t) async {
      t.view.physicalSize = const Size(1200, 6000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late AppState s;
      await t.runAsync(() async {
        s = AppState(await Db.open(path: p.join(kok.path, 'k$kayitli.db')));
        await s.load();
        if (kayitli) await s.saveMusteri(Musteri(ad: 'Mehmet', telefon: '+905320001122'));
      });
      final a = ilanAktarimi(sayfa)!;
      a.mulk.fotolar.add(const MedyaKaydi('yok.jpg', 'genel'));
      await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(home: MulkFormScreen(mulk: a.mulk, sayfadan: true, satici: a.satici)),
      ));
      await t.pump();
      expect(find.textContaining('Mehmet Örnek · 0532 000 11 22'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('Kaydet').first);
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.pump();
      expect(s.mulkler, hasLength(1));
      expect(s.musteriler, hasLength(1));
      expect(s.mulkler.single.sahipMusteriId, s.musteriler.single.id);
      expect(s.mulkler.single.fotolar, hasLength(1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }

  test('arama sonucu listesi ilan sayılmaz', () {
    expect(ilanAktarimi({'metin': List.generate(12, (i) => 'Satılık Daire $i\n120 m²\n5.${100 + i}.000 TL').join('\n')}), isNull);
  });

  testWidgets('webden ekle: link → robot kontrolü → form resim, video ve satıcıyla dolar', (t) async {
    t.view.physicalSize = const Size(1200, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => MulkFormScreen.webdenAl = null);
    late AppState s;
    late HttpServer srv;
    await t.runAsync(() async {
      s = AppState(await Db.open(path: p.join(kok.path, 'web.db')));
      await s.load();
      srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      srv.listen((r) {
        r.response.add(r.uri.path.endsWith('.mp4')
            ? [0, 0, 0, 24, ...'ftypmp42'.codeUnits, ...List.filled(500, 7)]
            : [0xFF, 0xD8, ...List.filled(40, 1)]);
        r.response.close();
      });
    });
    String yerel(Object? u) => '$u'.replaceFirst(RegExp(r'https://[^/]+'), 'http://127.0.0.1:${srv.port}');
    final ilan = {
      ...sayfa,
      'resimler': [for (final r in sayfa['resimler'] as List) {...r as Map, 'u': yerel(r['u'])}],
      'videolar': [for (final v in sayfa['videolar'] as List) yerel(v)],
    };
    final sahte = _SahteSayfa(ilan);
    MulkFormScreen.webdenAl = (c) => webdenEkle(c, sayfa: sahte);
    await t.pumpWidget(ChangeNotifierProvider.value(value: s, child: const MaterialApp(home: MulkFormScreen())));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('webden-ekle')));
    await t.pump(const Duration(milliseconds: 500));

    await t.enterText(find.byKey(const ValueKey('webden-link')), 'https://www.sahibinden.com/ilan/1234567890/detay');
    await t.pump();
    expect(sahte.acilan?.host, 'www.sahibinden.com', reason: 'yapıştırınca düğmesiz başlar');
    await t.pump(const Duration(seconds: 2));
    expect(find.text('SAYFA'), findsOneWidget, reason: 'robot kontrolü geçilsin diye sayfa görünür kalır');
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    for (var i = 0; i < 200 && find.byKey(const ValueKey('webden-link')).evaluate().isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('webden-link')), findsNothing);
    expect(sahte.kapandi, isTrue);
    expect(find.text("Yalıkavak'ta Deniz Manzaralı Lüks 3+1 Daire"), findsOneWidget);
    expect(find.text('12500000'), findsOneWidget);

    await t.runAsync(() async {
      await t.tap(find.text('Kaydet').first);
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await t.pump();
    final m = s.mulkler.single;
    expect((m.il, m.ilce, m.mahalle, m.m2, m.binaYasi), ('Muğla', 'Bodrum', 'Yalıkavak', 145, 5));
    expect((m.fotolar.length, m.videolar.length, m.enlem), (3, 1, 37.1042));
    expect(s.musteriById(m.sahipMusteriId)!.telefon, '0532 000 11 22');
    await t.runAsync(() async {
      for (final x in [...m.fotolar, ...m.videolar]) {
        expect(await (await FotoDeposu.dosya(x.ad)).exists(), isTrue);
      }
      await srv.close(force: true);
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  test('tarayıcıda "mülkü ekle" açık ilanı ekler, başka yerde boş form açar', () {
    for (final s in ['mülkü ekle', 'Bu ilanı portföye ekle', 'mülklere ekle', 'bunu ekle', 'bunu programa aktar']) {
      expect(asistanKisayol(s, tarayicida: true), 'sayfadan', reason: s);
    }
    expect(asistanKisayol('mülkü ekle'), 'yeni_mulk');
    expect(asistanKisayol('yeni mülk ekle', tarayicida: true), 'yeni_mulk');
    expect(asistanKisayol('müşteri ekle', tarayicida: true), 'yeni_musteri');
    expect(asistanKisayol('bu ilanı özetle', tarayicida: true), isNull);
  });
}
