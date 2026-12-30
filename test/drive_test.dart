// Google Drive yedeği: bağlanma, parçalı gönderme, kopunca kaldığı yerden sürme, eskileri silme, indirme, hatalar.
// Google yerine bu dosyadaki küçük sahte sunucu cevap verir.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/drive/drive.dart';
import 'package:emlak_asistan/masaustu/drive/kasa.dart';
import 'package:emlak_asistan/masaustu/tam_yedek.dart';
import 'package:emlak_asistan/models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class SahteGoogle {
  late HttpServer s;
  final dosyalar = <String, Map<String, dynamic>>{};
  final icerik = <String, List<int>>{};
  final oturumlar = <String, (Map<String, dynamic>, BytesBuilder)>{};
  var no = 0;
  String kapsam = 'https://www.googleapis.com/auth/drive.file';
  String? sinama; // code_challenge
  bool izinVar = true, dolu = false, erisimEski = false;
  int koparilacak = 0; // bu kadar parça alınınca cevap verilmeden bağlantı koparılır
  int parcaSayisi = 0, yenileme = 0;
  String get adres => 'http://127.0.0.1:${s.port}';

  Future<void> ac() async {
    s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((r) => _cevap(r).catchError((_) {}));
  }

  Future<void> _cevap(HttpRequest r) async {
    final b = await r.fold(BytesBuilder(), (BytesBuilder a, x) => a..add(x));
    final g = b.takeBytes();
    Future<void> yaz(int kod, Object? j) async {
      r.response.statusCode = kod;
      r.response.headers.contentType = ContentType.json;
      if (j != null) r.response.write(jsonEncode(j));
      await r.response.close();
    }

    final yol = r.uri.path;
    if (yol == '/token') {
      final a = Uri.splitQueryString(utf8.decode(g));
      if (!izinVar) return yaz(400, {'error': 'invalid_grant'});
      if (a['grant_type'] == 'authorization_code') {
        final ozet = base64Url.encode(sha256.convert(ascii.encode(a['code_verifier']!)).bytes).replaceAll('=', '');
        if (a['code'] != 'KOD' || ozet != sinama) return yaz(400, {'error': 'invalid_request'});
      } else {
        yenileme++;
        if (a['refresh_token'] != 'YENILEME') return yaz(400, {'error': 'invalid_grant'});
      }
      erisimEski = false;
      return yaz(200, {
        'access_token': 'ERISIM$yenileme',
        'expires_in': 3600,
        'scope': kapsam,
        if (a['grant_type'] == 'authorization_code') 'refresh_token': 'YENILEME',
      });
    }
    if (yol == '/revoke') return yaz(200, {});
    if (erisimEski || r.headers.value('authorization') != 'Bearer ERISIM$yenileme') return yaz(401, {});
    if (yol == '/drive/v3/about') {
      return yaz(200, {
        'user': {'emailAddress': 'ornek.ofis@example.com'},
      });
    }
    if (yol == '/upload/drive/v3/files') {
      if (dolu) {
        return yaz(403, {
          'error': {
            'errors': [
              {'reason': 'storageQuotaExceeded'},
            ],
          },
        });
      }
      final id = 'o${no++}';
      oturumlar[id] = (jsonDecode(utf8.decode(g)) as Map<String, dynamic>, BytesBuilder());
      r.response.headers.set('location', '$adres/oturum/$id');
      return yaz(200, null);
    }
    if (yol.startsWith('/oturum/')) {
      final (bilgi, gelen) = oturumlar[yol.split('/').last]!;
      final m = RegExp(r'bytes (?:(\d+)-(\d+)|\*)/(\d+)').firstMatch(r.headers.value('content-range')!)!;
      final toplam = int.parse(m.group(3)!);
      if (m.group(1) != null) {
        expect(int.parse(m.group(1)!), gelen.length, reason: 'parça kaldığı yerden gelmeli');
        expect(g.length, int.parse(m.group(2)!) - int.parse(m.group(1)!) + 1);
        gelen.add(g);
        parcaSayisi++;
        if (koparilacak > 0 && --koparilacak == 0) {
          (await r.response.detachSocket(writeHeaders: false)).destroy();
          return;
        }
      }
      if (gelen.length < toplam) {
        if (gelen.length > 0) r.response.headers.set('range', 'bytes=0-${gelen.length - 1}');
        return yaz(308, null);
      }
      final id = 'd${no++}';
      dosyalar[id] = {...bilgi, 'id': id, 'size': '$toplam'};
      icerik[id] = gelen.toBytes();
      return yaz(200, {'id': id, 'size': '$toplam'});
    }
    if (yol == '/drive/v3/files' && r.method == 'GET') {
      final tur = RegExp("value='(\\w+)'").firstMatch(r.uri.queryParameters['q']!)!.group(1);
      return yaz(200, {
        'files': [
          for (final d in dosyalar.values)
            if ((d['appProperties'] as Map)['compass'] == tur) d,
        ],
      });
    }
    if (yol == '/drive/v3/files' && r.method == 'POST') {
      final id = 'k${no++}';
      dosyalar[id] = {...jsonDecode(utf8.decode(g)) as Map<String, dynamic>, 'id': id};
      return yaz(200, {'id': id});
    }
    final id = yol.split('/').last;
    if (r.method == 'DELETE') {
      dosyalar.remove(id);
      return yaz(204, null);
    }
    r.response.add(icerik[id]!);
    await r.response.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late SahteGoogle g;
  late Drive d;
  late AppState s;
  late AgMotor m;
  String? sayfa;

  Drive yeniDrive() =>
      Drive()
        ..kimlik = 'ornek-kimlik'
        ..kokKlasor = kok
        ..girisAdresi = '${g.adres}/giris'
        ..anahtarAdresi = '${g.adres}/token'
        ..iptalAdresi = '${g.adres}/revoke'
        ..apiAdresi = g.adres
        ..parca = 256 * 1024
        ..bekleme = const Duration(milliseconds: 5);

  /// Kullanıcının tarayıcıda izin vermesi.
  Future<bool> tarayici(Uri u, {Map<String, String> cevap = const {'code': 'KOD'}, String? durum}) async {
    final q = u.queryParameters;
    expect(q['scope'], 'https://www.googleapis.com/auth/drive.file');
    expect(q['code_challenge_method'], 'S256');
    g.sinama = q['code_challenge'];
    unawaited(() async {
      final c = HttpClient();
      final r =
          await (await c.getUrl(
            Uri.parse(
              q['redirect_uri']!,
            ).replace(path: '/', queryParameters: {...cevap, 'state': durum ?? q['state']!}),
          )).close();
      sayfa = '${r.statusCode} ${await utf8.decodeStream(r)}';
    }());
    return true;
  }

  setUp(() async {
    HttpOverrides.global = null;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    kok = await Directory.systemTemp.createTemp('drive_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => kok.path,
    );
    g = SahteGoogle();
    await g.ac();
    s = AppState(await Db.open(path: p.join(kok.path, 'h.db')));
    await s.load();
    m = AgMotor()..kokKlasor = kok;
    await m.hazirla(s);
    await s.saveMulk(Mulk(baslik: 'Örnek daire', fiyat: 5));
    d = yeniDrive()..tarayiciAc = tarayici;
    sayfa = null;
  });
  tearDown(() async {
    await g.s.close(force: true);
    await s.db.db.close();
    await kok.delete(recursive: true);
  });

  /// Boyu belli sahte yedek (içeriği Drive için önemsiz).
  Future<OfisYedegi> yedek(DateTime t, {int boy = 700 * 1024, String tur = 'oto'}) async {
    final f = File(p.join(kok.path, TamYedek.dosyaAdi(t)));
    await f.writeAsBytes([for (var i = 0; i < boy; i++) (i * 7 + t.day) & 255]);
    return OfisYedegi(f, boy, {'tarih': t.toIso8601String(), 'tur': tur, 'mulk': 3, 'ofis': 'Örnek Emlak ' * 20});
  }

  test('bağlanır, izin düz yazıyla saklanmaz, program yeniden açılınca bağlı kalır, kesince silinir', () async {
    await d.bagla();
    expect((d.bagli, d.eposta, d.hata), (true, 'ornek.ofis@example.com', null));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(sayfa, startsWith('200'));
    expect(sayfa, contains('COMPASS PRO'));
    final kayit = File(p.join(kok.path, 'drive.json')).readAsStringSync();
    expect(kayit, isNot(contains('YENILEME')));
    expect(s.ayar.values.join(), isNot(contains('YENILEME')));
    final d2 = yeniDrive();
    await d2.yukle();
    expect(d2.bagli, isTrue);
    expect(await d2.liste(), isEmpty);
    await d2.kes();
    expect(d2.bagli, isFalse);
    expect(File(p.join(kok.path, 'drive.json')).existsSync(), isFalse);
  });

  test('izin verilmezse, sahte cevap gelirse ya da vazgeçilirse bağlanmaz', () async {
    Future<String> kod() async {
      try {
        await d.bagla();
        return 'bağlandı';
      } on DriveHata catch (e) {
        return e.kod;
      }
    }

    d.tarayiciAc = (u) => tarayici(u, cevap: {'error': 'access_denied'});
    expect(await kod(), 'kapsam');
    g.kapsam = 'openid';
    d.tarayiciAc = tarayici;
    expect(await kod(), 'kapsam');
    // Başka bir sayfanın gönderdiği cevap (yanlış state) sayılmaz.
    d.tarayiciAc = (u) => tarayici(u, durum: 'baska');
    Timer(const Duration(milliseconds: 300), d.vazgec);
    expect(await kod(), 'iptal');
    expect(sayfa, startsWith('404'));
    expect((d.bagli, d.baglaniyor), (false, false));
  });

  test('parça parça gönderir, bağlantı kopunca kaldığı yerden sürer, aynısını iki kez göndermez', () async {
    await d.bagla();
    final y = await yedek(DateTime(2026, 12, 30, 23));
    g.koparilacak = 2;
    final gorulen = <double>[];
    d.addListener(() => gorulen.add(d.ilerleme ?? -1));
    await d.gonder(s, y);
    expect(g.parcaSayisi, 3);
    expect(gorulen.any((x) => x > 0 && x < 1), isTrue);
    expect(d.ilerleme, isNull);
    final l = await d.liste();
    expect(l, hasLength(1));
    expect((l.single.bilgi.mulk, l.single.bilgi.tur, l.single.bilgi.boyut), (3, 'oto', y.boyut));
    expect(l.single.bilgi.tarih, y.tarih);
    for (final e in (g.dosyalar[l.single.id]!['appProperties'] as Map).entries) {
      expect(utf8.encode('${e.key}${e.value}').length, lessThanOrEqualTo(124), reason: '${e.key}');
    }
    await d.gonder(s, y);
    expect(await d.liste(), hasLength(1));
    expect(g.dosyalar.values.where((x) => x['name'] == Drive.klasorAdi), hasLength(1));
    final f = await d.indir(l.single, await Directory(p.join(kok.path, 'inen')).create());
    expect(await f.readAsBytes(), await y.dosya.readAsBytes());
  });

  test('süresi dolan izin kendiliğinden yenilenir', () async {
    await d.bagla();
    g.erisimEski = true;
    expect(await d.liste(), isEmpty);
    expect(g.yenileme, 1);
  });

  test('Drive’da 7 gün ve 12 ay kalır; başka ofisin ve elle alınan yedeğe dokunulmaz', () async {
    await d.bagla();
    void koy(DateTime t, String ofis, String tur) {
      final id = 'e${g.no++}';
      g.dosyalar[id] = {
        'id': id,
        'name': TamYedek.dosyaAdi(t),
        'size': '5',
        'appProperties': {'compass': 'ofis', 'o': ofis, 'tarih': t.toIso8601String(), 'tur': tur},
      };
    }

    await s.setAyar('ag_ofis_id', 'bizim');
    final simdi = DateTime(2026, 12, 30, 23);
    for (var i = 1; i < 60; i++) {
      koy(simdi.subtract(Duration(days: i)), 'bizim', 'oto');
      koy(simdi.subtract(Duration(days: i)), 'komsu', 'oto');
    }
    koy(DateTime(2020), 'bizim', 'elle');
    await d.gonder(s, await yedek(simdi, boy: 10));
    final l = await d.liste();
    expect(l.where((x) => x.ofisId == 'komsu'), hasLength(59));
    // 7 gün (Aralık'ın en yenisi içlerinde) + Kasım
    expect(l.where((x) => x.ofisId == 'bizim' && x.bilgi.tur == 'oto'), hasLength(8));
    expect(l.where((x) => x.bilgi.tur == 'elle'), hasLength(1));
  });

  test('yer yoksa, izin kalktıysa ya da internet yoksa nedeni saklanır', () async {
    await d.bagla();
    final y = await yedek(DateTime(2026, 12, 30, 23), boy: 10);
    Future<String?> dene() async {
      try {
        await d.gonder(s, y);
      } on DriveHata catch (_) {}
      return d.hata;
    }

    g.dolu = true;
    expect(await dene(), 'dolu');
    g.dolu = false;
    expect(await dene(), isNull);
    final api = d.apiAdresi;
    d.apiAdresi = 'http://127.0.0.1:1';
    expect(await dene(), 'ag');
    d.apiAdresi = api;
    g
      ..izinVar = false
      ..erisimEski = true;
    expect(await dene(), 'izin');
    expect(d.bagli, isTrue, reason: 'hesap adı görünsün, yeniden bağlansın');
  });

  test('günlük yedek kendiliğinden gider; gidemezse saatte bir denenir', () async {
    await m.otoYedekKontrol(simdi: DateTime(2026, 12, 30, 23, 1));
    expect(await d.otoKontrol(s, m), isFalse, reason: 'bağlı değil');
    await d.bagla();
    final t = DateTime(2026, 12, 30, 23, 2);
    g.dolu = true;
    expect(await d.otoKontrol(s, m, simdi: t), isFalse);
    g.dolu = false;
    expect(await d.otoKontrol(s, m, simdi: t.add(const Duration(minutes: 30))), isFalse);
    expect(await d.otoKontrol(s, m, simdi: t.add(const Duration(minutes: 61))), isTrue);
    expect(await d.otoKontrol(s, m, simdi: t.add(const Duration(hours: 3))), isFalse, reason: 'aynı yedek');
    final l = await d.liste();
    expect(l, hasLength(1));
    // Drive'dan inen yedek gerçekten açılır.
    final f = await d.indir(l.single, await Directory(p.join(kok.path, 'inen')).create());
    final a = await TamYedek.ac(f);
    expect(a.bilgi.mulk, 1);
    await a.temizle();
    await m.otoYedekKontrol(simdi: DateTime(2026, 12, 31, 23, 1));
    expect(await d.otoKontrol(s, m), isTrue);
    expect(await d.liste(), hasLength(2));
  });

  test('kasa: kapatılan yazı geri açılır', () {
    final k = Kasa.kapat('örnek-izin-ğüş');
    expect(k, isNot(contains('örnek')));
    expect(Kasa.ac(k), 'örnek-izin-ğüş');
    if (Platform.isWindows) expect(k, isNot(base64Encode(utf8.encode('örnek-izin-ğüş'))));
  });
}
