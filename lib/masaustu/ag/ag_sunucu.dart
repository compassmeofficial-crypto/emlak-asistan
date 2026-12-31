import 'dart:async';
import '../../gunluk.dart';
import 'dart:convert';
import 'dart:io';

import '../../tel/tel_sertifika.dart';
import 'ag_depo.dart';
import 'ag_ortak.dart';
import 'ofis_kodu.dart';

class _Baglanti {
  _Baglanti(this.ws, this.oturum);
  final WebSocket ws;
  final AgOturum oturum;
  String durum = 'cevrimici';
}

class _Kilit {
  _Kilit(this.kim, this.ad) : zaman = DateTime.now();
  final String kim, ad;
  DateTime zaman;
}

/// Ana makineyi devreden bilgisayarın işleri (motor yapar).
abstract class AgTasima {
  /// Ofisin tam yedeğini hazırlar: anahtar, boyut, sira, cihaz, cihazAd.
  Future<Map<String, Object?>> hazirla();
  Future<File?> dosya(String anahtar);

  /// Yeni ana makine ofisi kurdu. tamam | degisti (bu arada kayıt girildi, yeniden alınmalı); anahtar yanlışsa null.
  Future<String?> bitir(Map<String, dynamic> j, String adres);

  /// Cevap gittikten sonra bu bilgisayar yeni ana makineye bağlanır.
  Future<void> devret();
}

/// Ana bilgisayardaki ofis sunucusu: HTTP (veri, dosya, mesaj), canlı bağlantı (durum, kilit,
/// bildirim) ve ağda bulunma (UDP).
class AgSunucu {
  AgSunucu({
    required this.depo,
    required this.kimlik,
    required this.ofisId,
    required this.ofisAd,
    required this.onDegisim,
    required this.onMesaj,
    required this.onCanli,
    required this.kodlar,
    this.onIstek,
    this.tasima,
    this.port = AgSabit.httpPort,
    this.udpPort = AgSabit.udpPort,
  });

  final AgDepo depo;

  /// Bağlantı TLS ile şifrelidir; bağlı bilgisayarlar bu kimliği güvenlik koduyla tanır.
  final TelSertifika kimlik;
  final String ofisId;
  String ofisAd;
  /// İstenen port doluysa (ör. arkada eski bir kopya açık) yedek porta geçilir; bağlı
  /// bilgisayarlar portu ağ cevabından öğrenir.
  int port;
  final int udpPort;

  /// Bağlı bilgisayardan değişiklik geldi: ana bilgisayardaki ekranlar yenilensin.
  final Future<void> Function() onDegisim;

  /// Yeni mesaj ya da okundu bilgisi geldi (ana bilgisayardaki kullanıcı için).
  final void Function(AgMesaj m, bool yeni) onMesaj;

  /// Kişiler ya da kilitler değişti.
  final void Function() onCanli;

  /// Ofis kodu ve yönetici kodu denetimi.
  final KodDenetimi kodlar;

  /// Yeni katılma isteği geldi ya da biri sonuçlandı.
  final void Function()? onIstek;

  /// Ana makinenin yönetici koduyla başka bilgisayara taşınması.
  final AgTasima? tasima;

  HttpServer? _http;
  RawDatagramSocket? _udp;
  Timer? _temizlik;
  final _baglantilar = <_Baglanti>[];
  final _kopanlar = <String, ({String neden, DateTime zaman})>{};
  final _kilitler = <String, _Kilit>{};

  /// Ana bilgisayardaki kişinin durumu (pencere tepsideyse 'tepside').
  String anaDurum = 'cevrimici';

  bool get calisiyor => _http != null;
  int get bagliSayisi => {for (final b in _baglantilar) b.oturum.kullanici}.length;

  Future<void> baslat() async {
    final denenecek = port == 0 ? [0] : [port, for (var i = 2; i < 10; i++) port + i, 0];
    final tls = kimlik.sunucu();
    for (final no in denenecek) {
      try {
        _http = await HttpServer.bindSecure(InternetAddress.anyIPv4, no, tls);
        break;
      } catch (_) {}
    }
    if (_http == null) throw const SocketException('ofis ağı portu açılamadı');
    port = _http!.port;
    _http!.listen(_istek, onError: (_) {});
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort, reuseAddress: true);
      _udp!.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = _udp?.receive();
        if (d == null) return;
        if (utf8.decode(d.data, allowMalformed: true).trim() == AgSabit.araMesaji) {
          final cevap = '${AgSabit.anaMesaji}|$ofisId|$ofisAd|$port|$bagliSayisi';
          _udp?.send(utf8.encode(cevap), d.address, d.port);
        }
      });
    } catch (_) {
      // UDP açılamazsa bağlı bilgisayarlar kayıtlı adresle ya da elle yazılan IP ile bağlanır.
    }
    _temizlik = Timer.periodic(const Duration(minutes: 1), (_) => _suresiDolanlar());
  }

  Future<void> durdur() async {
    _temizlik?.cancel();
    for (final b in List.of(_baglantilar)) {
      await b.ws.close();
    }
    _baglantilar.clear();
    await _http?.close(force: true);
    _http = null;
    _udp?.close();
    _udp = null;
  }

  void _suresiDolanlar() {
    final simdi = DateTime.now();
    final once = _kilitler.length + _kopanlar.length;
    _kilitler.removeWhere((_, k) => simdi.difference(k.zaman) > AgSabit.kilitSuresi);
    _kopanlar.removeWhere((_, k) => simdi.difference(k.zaman) > AgSabit.cevrimdisiSuresi);
    if (_kilitler.length + _kopanlar.length != once) {
      _yayinKilitler();
      _yayinKisiler();
    }
  }

  // ---------- Canlı durum ----------

  /// Ofisteki herkesin durumu (bilgisayarı kapalı olanlar listede yok).
  Future<List<AgKisi>> kisiler() async {
    final adlar = {for (final k in await depo.kullanicilar()) k['kullanici'] as String: (k['ad'] as String?) ?? ''};
    final yon = depo.yonetici();
    final l = <String, AgKisi>{
      yon.kullanici: AgKisi(
        kullanici: yon.kullanici,
        ad: yon.ad,
        durum: anaDurum == 'cevrimici' ? 'cevrimici' : 'cevrimdisi',
        neden: anaDurum == 'cevrimici' ? '' : anaDurum,
      ),
    };
    _kopanlar.forEach((k, v) {
      if (v.neden != 'kapandi') {
        l[k] = AgKisi(kullanici: k, ad: adlar[k] ?? k, durum: 'cevrimdisi', neden: v.neden);
      }
    });
    for (final b in _baglantilar) {
      final k = b.oturum.kullanici;
      final cevrim = b.durum == 'cevrimici';
      if (l[k]?.cevrimici == true && !cevrim) continue;
      l[k] = AgKisi(
        kullanici: k,
        ad: b.oturum.ad,
        durum: cevrim ? 'cevrimici' : 'cevrimdisi',
        neden: cevrim ? '' : b.durum,
      );
    }
    return l.values.toList();
  }

  List<Map<String, Object?>> kilitler() => [
    for (final e in _kilitler.entries) {'anahtar': e.key, 'kim': e.value.kim, 'ad': e.value.ad},
  ];

  /// Kilidi alır; başkasındaysa sahibini döner.
  ({bool tamam, String kim, String ad}) kilit(String anahtar, String kim, String ad, bool al) {
    final k = _kilitler[anahtar];
    if (!al) {
      if (k != null && k.kim == kim) {
        _kilitler.remove(anahtar);
        _yayinKilitler();
      }
      return (tamam: true, kim: '', ad: '');
    }
    if (k != null && k.kim != kim && DateTime.now().difference(k.zaman) < AgSabit.kilitSuresi) {
      return (tamam: false, kim: k.kim, ad: k.ad);
    }
    if (k != null && k.kim == kim) {
      k.zaman = DateTime.now();
    } else {
      _kilitler[anahtar] = _Kilit(kim, ad);
      _yayinKilitler();
    }
    return (tamam: true, kim: kim, ad: ad);
  }

  void _kisininKilitleri(String kim) {
    final once = _kilitler.length;
    _kilitler.removeWhere((_, k) => k.kim == kim);
    if (_kilitler.length != once) _yayinKilitler();
  }

  /// Ana bilgisayarda son otomatik yedek alınamadıysa nedeni ("zaman|neden"); bağlanan herkese bildirilir.
  String? yedekHata;

  void yedekDurumu(String? hata) {
    yedekHata = hata;
    yayin({'tip': 'yedek', 'hata': hata});
  }

  void yayin(Map<String, Object?> olay, {bool Function(AgOturum o)? kime}) {
    final metin = jsonEncode(olay);
    for (final b in List.of(_baglantilar)) {
      if (kime != null && !kime(b.oturum)) continue;
      try {
        b.ws.add(metin);
      } catch (_) {}
    }
  }

  Future<void> _yayinKisiler() async {
    yayin({
      'tip': 'kisiler',
      'liste': [for (final k in await kisiler()) k.toJson()],
    });
    onCanli();
  }

  void _yayinKilitler() {
    yayin({'tip': 'kilitler', 'liste': kilitler()});
    onCanli();
  }

  void anaDurumu(String durum) {
    anaDurum = durum;
    _yayinKisiler();
  }

  void degisimVar() => yayin({'tip': 'degisim'});

  void yetkiDegisti() => yayin({'tip': 'yetki'});

  void mesajYayini(AgMesaj m, {bool yeni = true}) {
    yayin({
      'tip': yeni ? 'mesaj' : 'okundu',
      'mesaj': m.toJson(),
    }, kime: (o) => m.grup || m.kime == o.kullanici || m.kimden == o.kullanici);
  }

  // ---------- HTTP ----------

  Future<void> _istek(HttpRequest r) async {
    Gunluk.yaz('GELEN ofis ${r.method} ${r.uri.path} ← ${r.connectionInfo?.remoteAddress.address ?? '?'}');
    try {
      final yol = r.uri.path;
      if (yol == '/canli' && WebSocketTransformer.isUpgradeRequest(r)) {
        await _canli(r);
        return;
      }
      if (yol == '/durum') return await _json(r, {'ofisId': ofisId, 'ad': ofisAd, 'kisi': bagliSayisi});
      if (yol == '/giris' && r.method == 'POST') return await _giris(r);
      if (r.method == 'POST' && await _kodlu(r, yol)) return;
      final o = await depo.oturum(r.headers.value('x-compass-token') ?? r.uri.queryParameters['token']);
      if (o == null) return await _hata(r, HttpStatus.unauthorized);
      switch ((r.method, yol)) {
        case ('GET', '/ben'):
          return await _json(r, {'kullanici': o.kullanici, 'ad': o.ad, 'rol': o.rol, 'yetkiler': o.yetkiler});
        case ('POST', '/esitle'):
          return await _esitle(r, o);
        case ('GET', '/kullanicilar'):
          return await _json(r, {
            'liste': [
              for (final k in await depo.kullanicilar()) {'kullanici': k['kullanici'], 'ad': k['ad'], 'rol': k['rol']},
            ],
          });
        case ('GET', '/canlidurum'):
          return await _json(r, {
            'kisiler': [for (final k in await kisiler()) k.toJson()],
            'kilitler': kilitler(),
          });
        case ('POST', '/kilit'):
          final j = await _govde(r);
          final k = kilit(j['anahtar'] as String, o.kullanici, o.ad, j['al'] == true);
          return await _json(r, {'tamam': k.tamam, 'kim': k.kim, 'ad': k.ad});
        case ('POST', '/mesaj'):
          final gelen = AgMesaj.fromJson(await _govde(r));
          if (gelen.kimden != o.kullanici) return await _hata(r, HttpStatus.forbidden);
          if ((gelen.tur == 'talimat' || gelen.tur == 'bilgi') && !o.yonetici)
            return await _hata(r, HttpStatus.forbidden);
          final m = await depo.mesajEkle(gelen);
          mesajYayini(m);
          onMesaj(m, true);
          return await _json(r, m.toJson());
        case ('GET', '/istekler'):
          if (!o.yonetici) return await _hata(r, HttpStatus.forbidden);
          return await _json(r, {
            'liste': [for (final i in await depo.istekler()) i.toJson()],
          });
        case ('POST', '/istek-karar'):
          if (!o.yonetici) return await _hata(r, HttpStatus.forbidden);
          final j = await _govde(r);
          final sonuc = await depo.istekKarar((j['no'] as num).toInt(), j['onay'] == true);
          istekYayini();
          return await _json(r, {'sonuc': sonuc});
        case ('GET', '/mesajlar'):
          final sonra = int.tryParse(r.uri.queryParameters['sonra'] ?? '') ?? 0;
          return await _json(r, {
            'liste': [for (final m in await depo.mesajlar(sonra, o.kullanici)) m.toJson()],
          });
        case ('POST', '/okundu'):
          final j = await _govde(r);
          final l = await depo.okundu([for (final s in j['seqler'] as List) (s as num).toInt()], o.kullanici);
          for (final m in l) {
            mesajYayini(m, yeni: false);
            onMesaj(m, false);
          }
          return await _json(r, {'tamam': true});
        case ('PUT', '/dosya'):
          final ad = r.uri.queryParameters['ad'] ?? 'dosya';
          final ortak = r.uri.queryParameters['ortak'] == '1';
          final anahtar = await depo.dosyaKaydet(r, ad, o.kullanici, ortak: ortak);
          if (ortak) yayin({'tip': 'ortak'});
          if (ortak) onCanli();
          return await _json(r, {'anahtar': anahtar});
        case ('GET', '/ortak'):
          return await _json(r, {'liste': await depo.ortakDosyalar()});
        case ('GET', '/gecmis'):
          if ((r.uri.queryParameters['tablo'] ?? '').startsWith('ag_prim') && !o.yetkili(Yetki.komisyon)) {
            return await _hata(r, HttpStatus.forbidden);
          }
          final l = await depo.gecmis(
            r.uri.queryParameters['tablo'] ?? '',
            int.tryParse(r.uri.queryParameters['id'] ?? '') ?? 0,
          );
          return await _json(r, {
            'liste': [for (final x in l) x.toJson()],
          });
        case ('GET', '/gunluk'):
          if (!o.yonetici) return await _hata(r, HttpStatus.forbidden);
          final gun = DateTime.tryParse(r.uri.queryParameters['gun'] ?? '') ?? DateTime.now();
          return await _json(r, {
            'liste': [for (final x in await depo.gunluk(gun)) x.toJson()],
          });
      }
      if (r.method == 'GET' && yol.startsWith('/dosya/')) {
        final f = depo.dosya(yol.substring(7));
        return await _dosyaGonder(r, f);
      }
      if (yol.startsWith('/medya/')) {
        final f = depo.medya(Uri.decodeComponent(yol.substring(7)));
        if (f == null) return await _hata(r, HttpStatus.badRequest);
        if (r.method == 'GET') return await _dosyaGonder(r, f);
        if (r.method == 'PUT') {
          await f.parent.create(recursive: true);
          final sink = f.openWrite();
          await sink.addStream(r);
          await sink.close();
          return await _json(r, {'tamam': true});
        }
      }
      return await _hata(r, HttpStatus.notFound);
    } catch (e) {
      try {
        return await _hata(r, HttpStatus.internalServerError);
      } catch (_) {}
    }
  }

  void istekYayini() {
    yayin({'tip': 'istek'}, kime: (o) => o.yonetici);
    onIstek?.call();
  }

  static Map<String, Object?> _oturumCevabi((String, AgOturum, int) g) => {
    'token': g.$1,
    'kullanici': g.$2.kullanici,
    'ad': g.$2.ad,
    'rol': g.$2.rol,
    'yetkiler': g.$2.yetkiler,
    'aralik': g.$3,
  };

  /// Oturumsuz ama kodla korunan işlemler: katılma isteği ve ana makinenin taşınması. İşlem yapıldıysa true.
  Future<bool> _kodlu(HttpRequest r, String yol) async {
    if (!const {'/kod-sor', '/kod-dogrula', '/katil', '/katil-durum', '/tasi', '/tasi-dosya', '/tasindi'}.contains(yol)) {
      return false;
    }
    if (r.contentLength > 16384) {
      await _hata(r, HttpStatus.requestEntityTooLarge);
      return true;
    }
    final j = await _govde(r);
    switch (yol) {
      case '/kod-sor':
        final tur = j['tur'] as String? ?? '';
        final kalan = kodlar.kalan(tur);
        if (kalan != null) {
          await _json(r, {'bekle': kalan.inSeconds + 1});
        } else {
          final c = kodlar.sor(tur, j['istemci'] as String? ?? '');
          c == null ? await _hata(r, HttpStatus.notFound) : await _json(r, {...c, 'ofisId': ofisId, 'ofisAd': ofisAd});
        }
      case '/kod-dogrula':
        final c = kodlar.dogrula(j['soru'] as String? ?? '', j['kanit'] as String? ?? '', kimlik.iz);
        c == null ? await _hata(r, HttpStatus.unauthorized) : await _json(r, c);
      case '/katil':
        if (!kodlar.izinKullan(j['izin'], 'ofis')) {
          await _hata(r, HttpStatus.unauthorized);
        } else {
          final h = await depo.istekEkle(j);
          if (h == null) istekYayini();
          await _json(r, {'hata': h});
        }
      case '/katil-durum':
        final (d, o) = await depo.istekDurumu(j['gizli'] as String? ?? '');
        await _json(r, {
          'durum': d,
          if (o != null) ...{..._oturumCevabi(o), 'ofisId': ofisId, 'ofisAd': ofisAd},
        });
      case '/tasi':
        final t = tasima;
        if (t == null || !kodlar.izinKullan(j['izin'], 'yonetici')) {
          await _hata(r, HttpStatus.unauthorized);
        } else {
          await _json(r, await t.hazirla());
        }
      case '/tasi-dosya':
        await _dosyaGonder(r, await tasima?.dosya(j['anahtar'] as String? ?? ''));
      case '/tasindi':
        final c = await tasima?.bitir(j, r.connectionInfo?.remoteAddress.address ?? '');
        if (c == null) {
          await _hata(r, HttpStatus.unauthorized);
        } else {
          await _json(r, {'sonuc': c});
          if (c == 'tamam') unawaited(tasima!.devret());
        }
    }
    return true;
  }

  Future<Map<String, dynamic>> _govde(HttpRequest r) async =>
      Map<String, dynamic>.from(jsonDecode(await utf8.decoder.bind(r).join()) as Map);

  Future<void> _json(HttpRequest r, Object veri) async {
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(veri));
    await r.response.close();
  }

  Future<void> _hata(HttpRequest r, int kod) async {
    r.response.statusCode = kod;
    await r.response.close();
  }

  Future<void> _dosyaGonder(HttpRequest r, File? f) async {
    if (f == null || !await f.exists()) return _hata(r, HttpStatus.notFound);
    r.response.headers.contentType = ContentType.binary;
    r.response.contentLength = await f.length();
    await r.response.addStream(f.openRead());
    await r.response.close();
  }

  Future<void> _giris(HttpRequest r) async {
    final j = await _govde(r);
    final sonuc = await depo.giris(
      j['kullanici'] as String? ?? '',
      j['sifre'] as String? ?? '',
      j['cihaz'] as String? ?? '',
      j['cihazAd'] as String? ?? '',
    );
    if (sonuc == null) return _hata(r, HttpStatus.unauthorized);
    return _json(r, {..._oturumCevabi(sonuc), 'ofisId': ofisId, 'ofisAd': ofisAd});
  }

  Future<void> _esitle(HttpRequest r, AgOturum o) async {
    final j = await _govde(r);
    final gelen = <(int, AgDegisim)>[
      for (final g in (j['gidenler'] as List? ?? const []))
        ((g['seq'] as num).toInt(), AgDegisim.fromJson(Map<String, dynamic>.from(g as Map))),
    ];
    final sonuc = await depo.uygula(gelen, o);
    if (gelen.isNotEmpty) {
      await onDegisim();
      yayin({'tip': 'degisim'}, kime: (x) => x.cihaz != o.cihaz);
    }
    final sonSeq = (j['sonSeq'] as num?)?.toInt() ?? 0;
    // Ana bilgisayarda yedek geri yüklendiyse öncesinde kalan bilgisayar ofisi baştan alır.
    final tamIste = j['tam'] == true || sonSeq < await depo.tamSinir();
    final cevap = <String, Object?>{
      'kabul': sonuc.kabul,
      'red': [for (final d in sonuc.red) d.toJson()],
      'eksikMedya': sonuc.eksikMedya.toList(),
    };
    if (tamIste) {
      cevap['tam'] = await depo.tumu(o);
    } else {
      final l = await depo.degisimler(sonSeq, o);
      cevap['degisimler'] = [for (final d in l) d.toJson()];
      cevap['sonSeq'] = l.isEmpty ? await depo.sonSeq() : l.last.seq;
    }
    return _json(r, cevap);
  }

  Future<void> _canli(HttpRequest r) async {
    final o = await depo.oturum(r.uri.queryParameters['token']);
    if (o == null) return _hata(r, HttpStatus.unauthorized);
    final ws = await WebSocketTransformer.upgrade(r);
    ws.pingInterval = const Duration(seconds: 10);
    final b = _Baglanti(ws, o);
    _baglantilar.add(b);
    _kopanlar.remove(o.kullanici);
    await _yayinKisiler();
    ws.add(jsonEncode({'tip': 'kilitler', 'liste': kilitler()}));
    ws.add(jsonEncode({'tip': 'yedek', 'hata': yedekHata}));
    ws.listen(
      (veri) {
        try {
          final j = jsonDecode(veri as String) as Map<String, dynamic>;
          if (j['tip'] == 'durum') {
            final d = j['durum'] as String? ?? 'cevrimici';
            if (d == 'kapandi' || d == 'uyku' || d == 'cikti') {
              _kopanlar[o.kullanici] = (neden: d, zaman: DateTime.now());
            }
            b.durum = d;
            if (d != 'cevrimici') _kisininKilitleri(o.kullanici);
            _yayinKisiler();
          }
        } catch (_) {}
      },
      onDone: () {
        _baglantilar.remove(b);
        final digeri = _baglantilar.any((x) => x.oturum.kullanici == o.kullanici);
        if (!digeri) {
          _kopanlar.putIfAbsent(o.kullanici, () => (neden: 'baglanti', zaman: DateTime.now()));
          _kisininKilitleri(o.kullanici);
        }
        _yayinKisiler();
      },
      onError: (_) {},
    );
  }
}
