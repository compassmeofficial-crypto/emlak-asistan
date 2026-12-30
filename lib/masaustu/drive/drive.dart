import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_state.dart';
import '../../gunluk.dart';
import '../../l10n.dart';
import '../../tel/tel_esitleyici.dart';
import '../ag/ag_motor.dart';
import '../tam_yedek.dart';
import 'kasa.dart';

/// [kod]: ag (internet yok) | izin (bağlantı kaldırılmış) | dolu | kapsam (Drive izni verilmedi) | iptal | diger
class DriveHata implements Exception {
  const DriveHata(this.kod, [this.ayrinti = '']);
  final String kod, ayrinti;
  @override
  String toString() => 'DriveHata($kod) $ayrinti';
}

/// Drive'daki bir ofis yedeği.
class DriveYedegi {
  DriveYedegi(this.id, this.ad, this.ofisId, this.bilgi);
  final String id, ad, ofisId;
  final OfisYedegi bilgi;
}

/// Ofis yedeklerini yöneticinin kendi Google Drive'ına gönderir. İzin dardır (drive.file): program yalnızca kendi
/// oluşturduğu dosyaları görür. İzin anahtarı veritabanında değil, bu bilgisayarın klasöründe Windows korumasıyla
/// durur; yedeğe girmez, ofisteki öteki bilgisayarlara gitmez.
class Drive extends ChangeNotifier {
  Drive();
  static final ornek = Drive();

  static const _kimlik = String.fromEnvironment('GOOGLE_DRIVE_ID');
  static const _gizli = String.fromEnvironment('GOOGLE_DRIVE_GIZLI');
  static const _kapsam = 'https://www.googleapis.com/auth/drive.file';
  static const klasorAdi = 'Compass Pro Yedekleri';

  /// Drive'da kalan günlük yedek sayısı; ücretsiz Drive çabuk dolmasın diye bilgisayardakinden azdır.
  static const gunSayisi = 7;

  // Testler sahte sunucuya bağlanır.
  String kimlik = _kimlik;
  String girisAdresi = 'https://accounts.google.com/o/oauth2/v2/auth';
  String anahtarAdresi = 'https://oauth2.googleapis.com/token';
  String iptalAdresi = 'https://oauth2.googleapis.com/revoke';
  String apiAdresi = 'https://www.googleapis.com';
  Future<bool> Function(Uri) tarayiciAc = (u) => launchUrl(u, mode: LaunchMode.externalApplication);
  int parca = 8 * 1024 * 1024;
  Duration bekleme = const Duration(seconds: 2);
  Directory? kokKlasor;

  /// Bu derlemede Google kaydı var mı; yoksa Drive bölümü görünmez.
  bool get hazir => kimlik.isNotEmpty;

  Map<String, Object?> _d = {};
  bool _yuklendi = false;
  String? _erisim;
  DateTime _erisimSon = DateTime(0);

  bool get bagli => (_d['anahtar'] as String?)?.isNotEmpty ?? false;
  String get eposta => _d['eposta'] as String? ?? '';
  DateTime? get sonGonderim => DateTime.tryParse(_d['son'] as String? ?? '');

  /// Son işin hatası ([DriveHata.kod]); sorun yoksa null.
  String? get hata => _d['hata'] as String?;

  /// Süren işin ilerlemesi (0-1); iş yoksa null.
  double? ilerleme;
  bool get mesgul => ilerleme != null;
  bool baglaniyor = false;

  // ---------------- Kayıt ----------------

  Future<File> _dosya() async => File(p.join((kokKlasor ?? await getApplicationSupportDirectory()).path, 'drive.json'));

  Future<void> yukle() async {
    if (_yuklendi) return;
    _yuklendi = true;
    try {
      final f = await _dosya();
      if (await f.exists()) _d = Map<String, Object?>.from(jsonDecode(await f.readAsString()) as Map);
    } catch (e) {
      Gunluk.yaz('DRIVE kaydı okunamadı HATA $e');
      _d = {};
    }
    notifyListeners();
  }

  Future<void> _yaz(Map<String, Object?> yeni) async {
    _d = {..._d, ...yeni}..removeWhere((_, v) => v == null);
    notifyListeners();
    final f = await _dosya();
    final g = File('${f.path}.yeni');
    await g.writeAsString(jsonEncode(_d), flush: true);
    await g.rename(f.path);
  }

  @visibleForTesting
  void sinamaDurumu(Map<String, Object?> d, {double? ilerleme}) {
    _yuklendi = true;
    _d = d;
    this.ilerleme = ilerleme;
    notifyListeners();
  }

  // ---------------- Hesap ----------------

  static String _rastgele(int n) {
    final r = Random.secure();
    return base64Url.encode([for (var i = 0; i < n; i++) r.nextInt(256)]).replaceAll('=', '');
  }

  Completer<Map<String, String>>? _giris;

  /// Süren bağlanma beklemesini bırakır.
  void vazgec() {
    final g = _giris;
    if (g != null && !g.isCompleted) g.completeError(const DriveHata('iptal'));
  }

  /// Tarayıcıda Google'ın giriş sayfasını açar, cevabı bu bilgisayarda bekler.
  Future<void> bagla() async {
    if (baglaniyor) return;
    await yukle();
    baglaniyor = true;
    notifyListeners();
    final bekle = _giris = Completer<Map<String, String>>();
    HttpServer? sunucu;
    try {
      sunucu = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final donus = 'http://127.0.0.1:${sunucu.port}';
      final durum = _rastgele(24), dogrulayici = _rastgele(48);
      sunucu.listen((r) async {
        final q = r.uri.queryParameters;
        final bizim = r.uri.path == '/' && q['state'] == durum && (q.containsKey('code') || q.containsKey('error'));
        r.response.statusCode = bizim ? 200 : 404;
        r.response.headers.contentType = ContentType.html;
        if (bizim) r.response.write(_sayfa(q.containsKey('code')));
        await r.response.close();
        if (bizim && !bekle.isCompleted) bekle.complete(q);
      });
      final adres = Uri.parse(girisAdresi).replace(
        queryParameters: {
          'client_id': kimlik,
          'redirect_uri': donus,
          'response_type': 'code',
          'scope': _kapsam,
          'code_challenge': base64Url.encode(sha256.convert(ascii.encode(dogrulayici)).bytes).replaceAll('=', ''),
          'code_challenge_method': 'S256',
          'state': durum,
          'access_type': 'offline',
          'prompt': 'consent select_account',
        },
      );
      if (!await tarayiciAc(adres)) throw const DriveHata('diger', 'tarayıcı açılamadı');
      final q = await bekle.future.timeout(
        const Duration(minutes: 10),
        onTimeout: () => throw const DriveHata('iptal'),
      );
      if (q['code'] == null) throw DriveHata(q['error'] == 'access_denied' ? 'kapsam' : 'diger', '${q['error']}');
      final j = await _anahtarIste({
        'grant_type': 'authorization_code',
        'code': q['code']!,
        'code_verifier': dogrulayici,
        'redirect_uri': donus,
      });
      final yenileme = j['refresh_token'] as String?;
      if (!'${j['scope']}'.split(' ').contains(_kapsam) || yenileme == null) {
        throw DriveHata('kapsam', '${j['scope']}');
      }
      final (kod, u) = await _api('GET', '/drive/v3/about?fields=user(emailAddress)');
      if (kod != 200) throw _cevapHatasi(kod, u);
      await _yaz({
        'anahtar': Kasa.kapat(yenileme),
        'eposta': ((u['user'] as Map?)?['emailAddress'] as String?) ?? '',
        'son': null,
        'gonderilen': null,
        'hata': null,
      });
      Gunluk.yaz('DRIVE bağlandı');
    } catch (e) {
      Gunluk.yaz('DRIVE bağlanamadı HATA $e');
      _erisim = null;
      throw _cevir(e);
    } finally {
      _giris = null;
      // Tarayıcıya son sayfa gitsin.
      unawaited(Future<void>.delayed(const Duration(seconds: 1), () => sunucu?.close(force: true)));
      baglaniyor = false;
      notifyListeners();
    }
  }

  static String _sayfa(bool tamam) =>
      '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
      '<title>Compass Pro</title><body dir="auto" style="margin:0;height:100vh;display:flex;flex-direction:column;'
      'align-items:center;justify-content:center;gap:18px;background:#0B1F3A;color:#E8EEF8;'
      'font:18px Segoe UI,sans-serif;text-align:center;padding:24px;box-sizing:border-box">'
      '<div style="color:#E9B94E;font-size:30px;font-weight:700;letter-spacing:2px">COMPASS PRO</div>'
      '<div>${const HtmlEscape().convert(L.t(tamam ? 'drive.sayfa_tamam' : 'drive.sayfa_olmadi'))}</div>';

  /// Google'daki izni geri verir, kaydı siler. Drive'daki yedeklere dokunmaz.
  Future<void> kes() async {
    if (mesgul) return;
    final a = _d['anahtar'] as String?;
    _d = {};
    _erisim = null;
    notifyListeners();
    try {
      await (await _dosya()).delete();
    } catch (_) {}
    if (a == null) return;
    try {
      await _form(iptalAdresi, {'token': Kasa.ac(a)});
    } catch (e) {
      Gunluk.yaz('DRIVE izni geri verilemedi HATA $e');
    }
  }

  // ---------------- İstekler ----------------

  final _http =
      HttpClient()
        ..connectionTimeout = const Duration(seconds: 20)
        ..idleTimeout = const Duration(seconds: 15);

  static Future<Map<String, Object?>> _coz(HttpClientResponse c) async {
    final m = await c.transform(const Utf8Decoder(allowMalformed: true)).join();
    try {
      return Map<String, Object?>.from(jsonDecode(m) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<(int, Map<String, Object?>)> _form(String adres, Map<String, String> alan) async {
    final r = await _http.postUrl(Uri.parse(adres));
    r.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    r.write(alan.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&'));
    final c = await r.close().timeout(const Duration(seconds: 40));
    return (c.statusCode, await _coz(c));
  }

  Future<Map<String, Object?>> _anahtarIste(Map<String, String> alan) async {
    final (kod, j) = await _form(anahtarAdresi, {
      ...alan,
      'client_id': kimlik,
      if (_gizli.isNotEmpty) 'client_secret': _gizli,
    });
    if (kod != 200) {
      if (j['error'] == 'invalid_grant') throw const DriveHata('izin');
      throw DriveHata('diger', '$kod ${j['error']}');
    }
    _erisim = j['access_token'] as String;
    _erisimSon = DateTime.now().add(Duration(seconds: ((j['expires_in'] as num?)?.toInt() ?? 3600) - 120));
    return j;
  }

  Future<String> _erisimAl({bool yeni = false}) async {
    if (!yeni && _erisim != null && DateTime.now().isBefore(_erisimSon)) return _erisim!;
    final a = _d['anahtar'] as String?;
    if (a == null) throw const DriveHata('izin');
    final String y;
    try {
      y = Kasa.ac(a);
    } catch (_) {
      throw const DriveHata('izin', 'kasa');
    }
    await _anahtarIste({'grant_type': 'refresh_token', 'refresh_token': y});
    return _erisim!;
  }

  /// İstek gönderir; izin süresi dolmuşsa bir kez yeniler.
  Future<HttpClientResponse> _istek(
    String yontem,
    Uri adres, {
    Map<String, String> baslik = const {},
    List<int>? govde,
    Duration sure = const Duration(seconds: 60),
  }) async {
    for (var i = 0; ; i++) {
      final anahtar = await _erisimAl(yeni: i > 0);
      final r = await _http.openUrl(yontem, adres);
      r.followRedirects = false;
      r.headers.set('Authorization', 'Bearer $anahtar');
      baslik.forEach(r.headers.set);
      r.contentLength = govde?.length ?? 0;
      if (govde != null) r.add(govde);
      final c = await r.close().timeout(sure);
      if (c.statusCode != 401 || i > 0) return c;
      await c.drain<void>();
    }
  }

  Future<(int, Map<String, Object?>)> _api(String yontem, String yol, {Map<String, Object?>? json}) async {
    final c = await _istek(
      yontem,
      Uri.parse('$apiAdresi$yol'),
      baslik: {if (json != null) 'Content-Type': 'application/json; charset=UTF-8'},
      govde: json == null ? null : utf8.encode(jsonEncode(json)),
    );
    return (c.statusCode, await _coz(c));
  }

  static DriveHata _cevapHatasi(int kod, Map<String, Object?> j) {
    final h = j['error'];
    final neden = h is Map ? '${((h['errors'] as List?)?.firstOrNull as Map?)?['reason'] ?? h['status']}' : '$h';
    if (kod == 401) return const DriveHata('izin');
    if (neden == 'storageQuotaExceeded') return const DriveHata('dolu');
    if (neden == 'insufficientPermissions') return const DriveHata('kapsam');
    return DriveHata('diger', '$kod $neden');
  }

  static DriveHata _cevir(Object e) => switch (e) {
    DriveHata() => e,
    SocketException() || TimeoutException() || HandshakeException() || HttpException() => DriveHata('ag', '$e'),
    _ => DriveHata('diger', '$e'),
  };

  // ---------------- Yedekler ----------------

  /// Ofisin Drive'daki kimliği: aynı Google hesabında iki ofis varsa birinin yedeği ötekininkini silmesin.
  static Future<String> _ofisKimligi(AppState s) async {
    final a = s.ayar['ag_ofis_id'] ?? '';
    if (a.isNotEmpty) return a;
    if ((s.ayar['yedek_ofis'] ?? '').isEmpty) await s.setAyar('yedek_ofis', TelEsitleyici.yeniUuid());
    return s.ayar['yedek_ofis']!;
  }

  /// Drive'daki ofis yedekleri, en yenisi başta.
  Future<List<DriveYedegi>> liste() async {
    final l = <DriveYedegi>[];
    String? sayfa;
    try {
      do {
        final (kod, j) = await _api(
          'GET',
          Uri(
            path: '/drive/v3/files',
            queryParameters: {
              'q': "appProperties has { key='compass' and value='ofis' } and trashed = false",
              'fields': 'nextPageToken,files(id,name,size,appProperties)',
              'pageSize': '200',
              if (sayfa != null) 'pageToken': sayfa,
            },
          ).toString(),
        );
        if (kod != 200) throw _cevapHatasi(kod, j);
        for (final f in (j['files'] as List? ?? const []).cast<Map<String, dynamic>>()) {
          final o = Map<String, dynamic>.from(f['appProperties'] as Map? ?? const {});
          int n(String a) => int.tryParse('${o[a]}') ?? 0;
          final ad = f['name'] as String;
          l.add(
            DriveYedegi(
              f['id'] as String,
              ad,
              '${o['o']}',
              OfisYedegi(File(ad), int.tryParse('${f['size']}') ?? 0, {
                'tarih': o['tarih'],
                'tur': o['tur'],
                'surum': o['surum'],
                'ofis': o['ad'],
                'mulk': n('mulk'),
                'musteri': n('musteri'),
                'foto': n('foto'),
                'eksik': n('eksik'),
              }),
            ),
          );
        }
        sayfa = j['nextPageToken'] as String?;
      } while (sayfa != null);
    } catch (e) {
      Gunluk.yaz('DRIVE listesi alınamadı HATA $e');
      throw _cevir(e);
    }
    return l..sort((a, b) => b.bilgi.tarih.compareTo(a.bilgi.tarih));
  }

  Future<String> _klasor() async {
    final (kod, j) = await _api(
      'GET',
      Uri(
        path: '/drive/v3/files',
        queryParameters: {
          'q': "appProperties has { key='compass' and value='klasor' } and trashed = false",
          'fields': 'files(id)',
        },
      ).toString(),
    );
    if (kod != 200) throw _cevapHatasi(kod, j);
    final v = (j['files'] as List? ?? const []).firstOrNull;
    if (v != null) return (v as Map)['id'] as String;
    final (kod2, y) = await _api(
      'POST',
      '/drive/v3/files?fields=id',
      json: {
        'name': klasorAdi,
        'mimeType': 'application/vnd.google-apps.folder',
        'appProperties': {'compass': 'klasor'},
      },
    );
    if (kod2 != 200) throw _cevapHatasi(kod2, y);
    return y['id'] as String;
  }

  /// Drive özellik değeri en çok 124 bayttır (anahtarla birlikte).
  static String _kisa(String s) {
    var k = s;
    while (utf8.encode(k).length > 110) {
      k = k.substring(0, k.length - 1);
    }
    return k;
  }

  /// Yedeği gönderir; aynı yedek Drive'da varsa yeniden göndermez. Sonra eskileri siler.
  Future<void> gonder(AppState s, OfisYedegi y) async {
    if (mesgul) throw const DriveHata('diger', 'gönderim sürüyor');
    ilerleme = 0;
    notifyListeners();
    try {
      await yukle();
      final ofis = await _ofisKimligi(s);
      final ad = p.basename(y.dosya.path);
      var drivedaki = await liste();
      if (!drivedaki.any((d) => d.ad == ad && d.ofisId == ofis && d.bilgi.boyut == y.boyut)) {
        await _parcaliGonder(y, ad, ofis);
        drivedaki = await liste();
      }
      await _yaz({'son': DateTime.now().toIso8601String(), 'gonderilen': ad, 'hata': null});
      Gunluk.yaz('DRIVE yedek gönderildi $ad');
      final bizim = {
        for (final d in drivedaki)
          if (d.ofisId == ofis && d.ad != ad) d.bilgi: d.id,
      };
      final yeni = drivedaki.where((d) => d.ofisId == ofis && d.ad == ad).firstOrNull?.bilgi;
      for (final e in TamYedek.fazlalar([if (yeni != null) yeni, ...bizim.keys], gun: gunSayisi)) {
        final id = bizim[e];
        if (id == null) continue;
        final (kod, _) = await _api('DELETE', '/drive/v3/files/$id');
        if (kod >= 300) Gunluk.yaz('DRIVE eskisi silinemedi HATA $kod');
      }
    } catch (e) {
      final h = _cevir(e);
      Gunluk.yaz('DRIVE yedek gönderilemedi HATA $h');
      if (bagli) await _yaz({'hata': h.kod});
      throw h;
    } finally {
      ilerleme = null;
      notifyListeners();
    }
  }

  Future<void> _parcaliGonder(OfisYedegi y, String ad, String ofis) async {
    final boy = y.boyut;
    final c = await _istek(
      'POST',
      Uri.parse('$apiAdresi/upload/drive/v3/files?uploadType=resumable&fields=id,size'),
      baslik: {
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'application/octet-stream',
        'X-Upload-Content-Length': '$boy',
      },
      govde: utf8.encode(
        jsonEncode({
          'name': ad,
          'parents': [await _klasor()],
          'appProperties': {
            'compass': 'ofis',
            'o': ofis,
            'ad': _kisa(y.ofis),
            'tarih': y.tarih.toIso8601String(),
            'tur': y.tur,
            'surum': _kisa(y.surum),
            'mulk': '${y.mulk}',
            'musteri': '${y.musteri}',
            'foto': '${y.foto}',
            'eksik': '${y.eksik}',
          },
        }),
      ),
    );
    final oturum = c.headers.value('location');
    final j = await _coz(c);
    if (c.statusCode != 200 || oturum == null) throw _cevapHatasi(c.statusCode, j);
    final adres = Uri.parse(oturum);

    final f = await y.dosya.open();
    try {
      var yer = 0, ariza = 0;
      var sor = false; // bağlantı koptuysa nerede kalındığı sorulur
      while (true) {
        try {
          final HttpClientResponse r;
          if (sor) {
            r = await _istek('PUT', adres, baslik: {'Content-Range': 'bytes */$boy'});
          } else {
            await f.setPosition(yer);
            final Uint8List b = await f.read(min(parca, boy - yer));
            r = await _istek(
              'PUT',
              adres,
              baslik: {'Content-Range': 'bytes $yer-${yer + b.length - 1}/$boy'},
              govde: b,
              sure: const Duration(minutes: 10),
            );
          }
          final cevap = await _coz(r);
          if (r.statusCode == 200 || r.statusCode == 201) {
            if ('${cevap['size']}' != '$boy') throw DriveHata('diger', 'boy ${cevap['size']}/$boy');
            return;
          }
          if (r.statusCode == 308) {
            final son = RegExp(r'-(\d+)$').firstMatch(r.headers.value('range') ?? '')?.group(1);
            final yeni = son == null ? 0 : int.parse(son) + 1;
            if (yeni > yer) ariza = 0;
            yer = yeni;
            sor = false;
            ilerleme = yer / boy;
            notifyListeners();
          } else if (r.statusCode >= 500 || r.statusCode == 429) {
            throw HttpException('sunucu ${r.statusCode}');
          } else {
            throw _cevapHatasi(r.statusCode, cevap);
          }
        } on DriveHata {
          rethrow;
        } catch (e) {
          if (e is FileSystemException || ++ariza > 5) rethrow;
          await Future<void>.delayed(bekleme * (1 << (ariza - 1)));
          sor = true;
        }
      }
    } finally {
      await f.close();
    }
  }

  /// Drive'daki yedeği [hedef] klasörüne indirir.
  Future<File> indir(DriveYedegi y, Directory hedef) async {
    if (mesgul) throw const DriveHata('diger', 'iş sürüyor');
    ilerleme = 0;
    notifyListeners();
    final f = File(p.join(hedef.path, 'drive.${TamYedek.uzanti}'));
    try {
      final c = await _istek('GET', Uri.parse('$apiAdresi/drive/v3/files/${y.id}?alt=media'));
      if (c.statusCode != 200) throw _cevapHatasi(c.statusCode, await _coz(c));
      final yaz = f.openWrite();
      var gelen = 0;
      try {
        await yaz.addStream(
          c.timeout(const Duration(seconds: 60)).map((b) {
            gelen += b.length;
            final i = y.bilgi.boyut == 0 ? 0.0 : gelen / y.bilgi.boyut;
            if (i - ilerleme! >= 0.01) {
              ilerleme = i;
              notifyListeners();
            }
            return b;
          }),
        );
      } finally {
        await yaz.close();
      }
      if (gelen != y.bilgi.boyut) throw DriveHata('ag', 'boy $gelen/${y.bilgi.boyut}');
      return f;
    } catch (e) {
      Gunluk.yaz('DRIVE yedek indirilemedi HATA $e');
      throw _cevir(e);
    } finally {
      ilerleme = null;
      notifyListeners();
    }
  }

  DateTime? _sonDeneme;

  /// Yeni bir günlük yedek alındıysa Drive'a gönderir. Gönderilemezse saatte bir yeniden dener.
  Future<bool> otoKontrol(AppState s, AgMotor ag, {DateTime? simdi}) async {
    if (!hazir || ag.bagliMod || !ag.otoYedekAcik || ag.yedekte || mesgul || baglaniyor) return false;
    await yukle();
    if (!bagli) return false;
    // İzin kalktıysa yeniden bağlanana kadar denemek işe yaramaz.
    if (hata == 'izin' || hata == 'kapsam') return false;
    final t = simdi ?? DateTime.now();
    if (hata != null && _sonDeneme != null && t.difference(_sonDeneme!) < const Duration(hours: 1)) return false;
    final damga = s.ayar['oto_yedek_son'] ?? '';
    if (damga.isEmpty || (hata == null && _d['damga'] == damga)) return false;
    _sonDeneme = t;
    final y = (await ag.yedekler()).where((y) => y.tur == 'oto' || y.tur == 'elle').firstOrNull;
    try {
      if (y != null && _d['gonderilen'] != p.basename(y.dosya.path)) await gonder(s, y);
      await _yaz({'damga': damga, 'hata': null});
      return true;
    } catch (_) {
      return false; // nedeni günlükte ve Yedekleme sayfasında
    }
  }
}
