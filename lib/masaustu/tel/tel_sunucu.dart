import 'dart:async';
import '../../gunluk.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../app_state.dart';
import '../../foto.dart';
import '../../tel/tel_esitleyici.dart';
import '../ag/ag_motor.dart';
import '../kimlik.dart';
import 'eslesme_anahtari.dart';

/// Bilgisayar tarafı: telefondaki Compass Pro bu bilgisayarın karekodunu taratınca bağlanır.
/// Bilgileri tutmayan telefona hiçbir veri verilmez ve ondan veri alınmaz. Kayıtlara yalnızca iki tarafta da
/// onaylanmış telefon, kendi anahtarıyla ulaşır.
class TelSunucu extends ChangeNotifier {
  TelSunucu._();
  static final ornek = TelSunucu._();

  AppState? _s;
  TelEsitleyici? _e;
  HttpServer? _http;
  RawDatagramSocket? _udp;
  Timer? _tarayici;
  Future<void> _sira = Future.value();
  List<String> adresler = [];

  /// Programı en son kilitleyen profil farkı (aynı fark tekrar tekrar kilitlemesin).
  String? _sonFark;

  /// Telefonun bağlandığı port. 47830 doluysa (ör. başka bir program) yedek port kullanılır;
  /// karekod ve ağ cevabı gerçek portu taşır, telefon tarafı değişmez.
  int port = TelSabit.port;

  /// Eşleşmiş telefonun bilgileri artık tutmuyorsa dolar; masaüstü kabuğu kilit ekranını açar.
  /// Eşleşme denemesi programı kilitlemez.
  final kilit = ValueNotifier<DateTime?>(null);

  /// Yanlış bilgiyle eşleşme denendi: bilgisayarda uyarı gösterilir.
  final yanlisDeneme = ValueNotifier<YanlisDeneme?>(null);

  /// Süren eşleşme isteği: telefon bilgileri iki tarafta da gösterilir, iki taraf da onaylar.
  final talep = ValueNotifier<EslesmeTalebi?>(null);

  /// Son eşitlemenin özeti (gelen, giden); kısa bildirim için.
  final bildirim = ValueNotifier<(int, int)?>(null);

  Map<String, String> get _ayar => _s?.ayar ?? const {};

  /// Testler saati ilerletebilsin diye.
  @visibleForTesting
  static DateTime Function() saat = DateTime.now;
  EslesmeKodu _kod = EslesmeKodu();
  DenemeSiniri _sinir = DenemeSiniri();
  TelCihazlar? _cihazlar;
  Timer? _kodSaati;

  /// Karekodun şu anki anahtarı.
  String get anahtar => _kod.kod;
  String _iz = '';
  String get ad => Platform.localHostname;
  DateTime? get sonEsitleme => DateTime.tryParse(_ayar['tel_son'] ?? '');

  /// Karekod yalnızca profilde ad ve yetki numarası dolunca oluşur.
  bool get hazir => (_s?.adSoyad.trim().isNotEmpty ?? false) && (_s?.yetkiNo.trim().isNotEmpty ?? false);

  /// Sunucu çalışıyor ve eşleşmiş telefon yok: eşleşme hatırlatılabilir.
  bool get eslesmemis => _s != null && _cihazlar != null && !_cihazlar!.varMi;

  /// Sonuçsuz kalan eşleşme denemeleri (eski karekod, tutmayan bilgi, yarıda kalan istek). Yalnızca telefon
  /// bu bilgisayara ulaşabildiyse artar. Bilgisayarda bilerek "Vazgeç" demek sayılmaz.
  final basarisiz = ValueNotifier<int>(0);

  /// Bu oturumda tamamlanan eşleşme sayısı (açık karekod penceresi bununla kapanır).
  int eslesen = 0;

  /// Telefonun kendi kamerasının açtığı karekod.
  String get karekod => TelSabit.karekod(anahtar: anahtar, iz: _iz, ad: ad, adresler: adresler, port: port);

  /// Kameradan açılmayı bilmeyen telefon sürümleri için, uygulama içinden okunan karekod.
  String get eskiKarekod =>
      TelSabit.eskiKarekod(anahtar: anahtar, iz: _iz, ad: ad, adresler: adresler, port: port);

  /// Bilgisayarda bir şey değişince artar. Telefon birkaç saniyede bir bakar, değiştiyse hemen eşitler.
  /// Telefonun kendi eşitlemesi saymaz; yoksa iki telefon birbirini durmadan uyandırırdı.
  int _degisim = 0;
  bool _telefonEsitliyor = false;
  void _kayitDegisti() {
    if (!_telefonEsitliyor) _degisim++;
  }

  Future<void> baslat(AppState s) async {
    if (_s != null) return;
    _s = s;
    _sira = Future.value(); // kapanışta yarım kalan iş yeni oturumu bekletmesin
    _e = TelEsitleyici(s.db);
    await _e!.kur();
    s.addListener(_kayitDegisti);
    // Yeni kimlikle anahtar da değişir: eskisi şifresiz bağlantı döneminde ağda açık gitmiş olabilir,
    // telefon karekodu yeniden taratır.
    final (kimlik, yeni) = await kimlikGetir(s, 'tel');
    if (yeni || (_ayar['tel_anahtar'] ?? '').isEmpty) await s.setAyar('tel_anahtar', TelEsitleyici.yeniUuid());
    _cihazlar = TelCihazlar(s);
    await _cihazlar!.gecis([
      for (final x in await s.db.db.query('tel_durum', columns: ['cihaz'], distinct: true)) '${x['cihaz']}',
    ]);
    _kod = EslesmeKodu(() => saat());
    _sinir = DenemeSiniri(() => saat());
    _koduYenile();
    _iz = kimlik.iz;
    adresler = adresSec(await agOku());
    _http = await portAc([TelSabit.port, for (var i = 2; i < 10; i++) TelSabit.port + i, 0], kimlik.sunucu());
    if (_http != null) {
      port = _http!.port;
      _http!.listen((r) => unawaited(_istek(r)));
      Gunluk.yaz('TELEFON sunucusu port $port');
    } else {
      Gunluk.yaz('TELEFON sunucusu açılamadı');
    }
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, TelSabit.udpPort, reuseAddress: true);
      _udp!.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = _udp?.receive();
        if (d == null || !hazir) return;
        final parca = utf8.decode(d.data, allowMalformed: true).split('|');
        if (parca.length >= 2 && parca[0] == TelSabit.araMesaji && _ozetTanir(parca[1])) {
          _udp?.send(utf8.encode('${TelSabit.cevapMesaji}|${parca[1]}|$port'), d.address, d.port);
        }
      });
    } catch (_) {}
    // Değişiklik zamanları doğru kalsın diye kayıtlar arada bir taranır.
    _tarayici = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_kod.eskidi) _koduYenile(); // bilgisayar uykudayken zamanlayıcı işlemez
      unawaited(agiYenile());
      _sirayla(() async => _e?.tara());
    });
    notifyListeners();
  }

  /// Karekod ekranda da kendiliğinden yenilenir.
  void _koduYenile() {
    _kod.yenile();
    _kodSaati?.cancel();
    _kodSaati = Timer(EslesmeKodu.omur, _koduYenile);
    notifyListeners();
  }

  bool _ozetTanir(String ozet) =>
      (!_kod.eskidi && ozet == TelSabit.anahtarOzeti(_kod.kod)) || (_cihazlar?.ozetVar(ozet) ?? false);

  Future<void> durdur() async {
    _s?.removeListener(_kayitDegisti);
    _tarayici?.cancel();
    _kodSaati?.cancel();
    talep.value?.bitir('iptal');
    talep.value = null;
    yanlisDeneme.value = null;
    await _http?.close(force: true);
    _udp?.close();
    _http = null;
    _udp = null;
    _s = null;
  }

  /// Profil resminde hangi taraf kazanır: 'tel', 'pc' ya da null (aynı). Daha yeni değişen
  /// kazanır; ikisinde de zaman yoksa (eski sürüm) resmi olan, ikisinde de varsa telefon geçer.
  @visibleForTesting
  static String? profilResmiKazanan({required String telFoto, required int telZaman, required String pcFoto, required int pcZaman}) {
    if (telFoto == pcFoto) return null;
    if (telZaman != pcZaman) return telZaman > pcZaman ? 'tel' : 'pc';
    if (telFoto.isEmpty) return 'pc';
    return 'tel';
  }

  /// Telefondaki ve bilgisayardaki profil bilgilerinden farklı olanların adları.
  /// Büyük/küçük harf ve fazla boşluk önemsenmez; telefon numarasında yalnızca son 10 rakam.
  @visibleForTesting
  static List<String> profilFarki({required Map<String, String> telefonda, required Map<String, String> bilgisayarda}) {
    String yazi(String v) => v
        .replaceAll('I', 'ı')
        .replaceAll('İ', 'i')
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    String numara(String v) {
      final r = v.replaceAll(RegExp(r'\D'), '');
      return r.length > 10 ? r.substring(r.length - 10) : r;
    }
    return [
      for (final a in ['ad', 'ofis', 'telefon'])
        if ((a == 'telefon' ? numara : yazi)(telefonda[a] ?? '') != (a == 'telefon' ? numara : yazi)(bilgisayarda[a] ?? '')) a,
    ];
  }

  /// Sırayla dener, ilk açılan sunucuyu döner (0: Windows'un verdiği boş port).
  @visibleForTesting
  static Future<HttpServer?> portAc(List<int> portlar, SecurityContext tls) async {
    for (final no in portlar) {
      try {
        return await HttpServer.bindSecure(InternetAddress.anyIPv4, no, tls);
      } catch (_) {}
    }
    return null;
  }

  /// Ağ bağdaştırıcılarının adı ve IPv4 adresleri (testler değiştirebilir).
  @visibleForTesting
  static Future<List<(String, String)>> Function() agOku = _agOku;
  static Future<List<(String, String)>> _agOku() async {
    try {
      return [
        for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
          for (final a in i.addresses)
            if (!a.isLoopback) (i.name, a.address),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Karekoda yazılacak adresler: yalnızca yerel ağ adresleri, en fazla 3 tane. Sanal bağdaştırıcılar
  /// (VPN, Hyper-V) ve otomatik adresler (169.254) karekodu büyütüp okunmaz hale getiriyordu;
  /// sanal olanlar gerçek ağın önüne geçmez.
  @visibleForTesting
  static List<String> adresSec(List<(String, String)> ag) {
    bool ozel(String a) {
      if (a.startsWith('192.168.') || a.startsWith('10.')) return true;
      final p = a.split('.');
      final b = p.length == 4 ? int.tryParse(p[1]) ?? 0 : 0;
      return a.startsWith('172.') && b >= 16 && b <= 31;
    }
    final sanal = RegExp(r'vethernet|virtual|vmware|hyper-?v|wsl|docker|vpn|\btap\b|tailscale|zerotier|wireguard', caseSensitive: false);
    final hepsi = [for (final x in ag) if (!x.$2.startsWith('169.254.')) x];
    final yerel = [for (final x in hepsi) if (ozel(x.$2)) x];
    int sira((String, String) x) => (sanal.hasMatch(x.$1) ? 2 : 0) + (x.$2.startsWith('192.168.') ? 0 : 1);
    final l = yerel.isNotEmpty ? yerel : hepsi;
    return [
      for (var s = 0; s < 4; s++)
        for (final x in l)
          if (sira(x) == s) x.$2,
    ].take(3).toList();
  }

  /// Wi-Fi sonradan bağlandıysa ya da ağ değiştiyse karekod yeni adresi taşısın. Ağ yokken eski adresler kalır.
  Future<void> agiYenile() async {
    final yeni = adresSec(await agOku());
    if (_s == null || yeni.isEmpty || listEquals(yeni, adresler)) return;
    adresler = yeni;
    Gunluk.yaz('TELEFON karekodu yeni ağ adresiyle yenilendi');
    notifyListeners();
  }

  Future<T> _sirayla<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _sira = _sira.then((_) async {
      try {
        c.complete(await f());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<void> _yaz(HttpRequest r, int kod, [Object? json]) async {
    r.response.statusCode = kod;
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(json ?? const {}));
    await r.response.close();
  }

  /// Kayıtlara ulaşan isteklerde: telefon iki tarafta da onaylanmış mı ve yetki numarası hâlâ tutuyor mu?
  /// Karekodun anahtarı burada geçmez.
  Future<bool> _yetkili(HttpRequest r) async {
    final s = _s;
    if (s == null ||
        !hazir ||
        !await _cihazlar!.tanir(_baslik(r, 'x-tel-cihaz'), _baslik(r, 'x-tel-anahtar'), _ip(r))) {
      await _yaz(r, 401, {'hata': 'anahtar'});
      return false;
    }
    if (!_yetkiTutar(r)) {
      kilit.value = DateTime.now();
      await _yaz(r, 403, {'hata': 'yetkisiz'});
      return false;
    }
    return true;
  }

  static String _baslik(HttpRequest r, String ad) => (r.headers.value(ad) ?? '').trim();
  static String _ip(HttpRequest r) => r.connectionInfo?.remoteAddress.address ?? '';

  bool _yetkiTutar(HttpRequest r) {
    final yetki = _baslik(r, 'x-tel-yetki');
    return yetki.isNotEmpty && yetki == _s!.yetkiNo.trim();
  }

  /// Bilgileri tutmayan telefon: yalnızca bu deneme reddedilir, program kilitlenmez.
  Future<void> _reddet(HttpRequest r, Map<String, dynamic> j, List<String> farkli) async {
    basarisiz.value++;
    final durdu = _sinir.yanlis();
    Gunluk.yaz('EŞLEŞME reddedildi: farklı ${farkli.isEmpty ? 'yetki' : farkli.join(',')}${durdu ? ', eşleştirme durdu' : ''}');
    if (durdu) _koduYenile(); // elindeki karekod da işe yaramasın
    final telefon = '${j['telefon'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
    yanlisDeneme.value = YanlisDeneme(
      telefon: telefon.length > 60 ? telefon.substring(0, 60) : telefon,
      ip: _ip(r),
      durdu: durdu,
    );
    await _yaz(r, 403, farkli.isEmpty ? {'hata': 'yetkisiz'} : {'hata': 'farkli', 'alanlar': farkli});
  }

  /// 1. adım: karekodu okutan telefon kendini tanıtır; bilgiler tutuyorsa bilgisayarda onay penceresi açılır.
  Future<void> _tanis(HttpRequest r) async {
    final cihaz = _baslik(r, 'x-tel-cihaz');
    if (_s == null || !hazir || !_kod.gecerli(_baslik(r, 'x-tel-anahtar'))) {
      basarisiz.value++;
      return _yaz(r, 401, {'hata': 'anahtar'});
    }
    if (cihaz.isEmpty || cihaz.length > 80) return _yaz(r, 400);
    if (_sinir.kalan case final k?) return _yaz(r, 429, {'hata': 'bekle', 'saniye': k.inSeconds + 1});
    final kod = _kod.kod;
    final j = await _govde(r, sinir: 8192);
    if (!_yetkiTutar(r)) return _reddet(r, j, const []);
    // Yetki numarasıyla birlikte ad soyad, şirket ve telefon da aynı olmalı (resim hariç).
    final farkli = _farkli(j);
    if (farkli.isNotEmpty) return _reddet(r, j, farkli);
    talep.value?.bitir('iptal');
    final t = EslesmeTalebi(
      id: TelEsitleyici.yeniUuid(),
      cihaz: cihaz,
      kod: kod,
      kisi: '${j['kisi'] ?? ''}',
      ofis: '${j['ofis'] ?? ''}',
      telefon: '${j['telefon'] ?? ''}',
      ip: _ip(r),
      yetki: _s!.yetkiNo.trim(),
    );
    t.durum.addListener(() {
      if (t.durum.value == 'iptal') basarisiz.value++;
    });
    talep.value = t;
    await _yaz(r, 200, {
      'talep': t.id,
      'ad': ad,
      'kisi': _s!.adSoyad,
      'ofis': _s!.ofis,
      'yetki': EslesmeTalebi.son4(_s!.yetkiNo),
    });
  }

  /// Süren istek bu telefonun mu? Karekod arada yenilense de istek başladığı anahtarla tamamlanır.
  EslesmeTalebi? _talebi(HttpRequest r, Map<String, dynamic> j) {
    final t = talep.value;
    final benim =
        t != null &&
        !t.bitti &&
        t.id == j['talep'] &&
        t.cihaz == _baslik(r, 'x-tel-cihaz') &&
        t.kod == _baslik(r, 'x-tel-anahtar') &&
        _yetkiTutar(r);
    return benim ? t : null;
  }

  /// 2. adım: telefonda "Eşleştir"e basıldı; bilgisayardaki onay beklenir (en fazla 90 sn).
  Future<void> _esle(HttpRequest r) async {
    final j = await _govde(r, sinir: 8192);
    final t = _s == null ? null : _talebi(r, j);
    if (t == null) return _yaz(r, 409, {'hata': 'talep'});
    t.telefonOnayladi();
    final karar = await t.karar.future.timeout(const Duration(seconds: 90), onTimeout: () => false);
    if (!karar || t.bitti || _s == null) {
      t.bitir(t.durum.value == 'reddedildi' ? 'reddedildi' : 'iptal');
      return _yaz(r, 409, {'hata': t.durum.value});
    }
    // Telefon kendi anahtarını alır. Bunu bilmeyen eski sürüm okuttuğu anahtarı saklar; o anahtar bu andan
    // sonra yalnızca o telefonda geçer, karekod olarak bir daha kullanılmaz.
    final kendi = j['kendi'] == true;
    final yeni = kendi ? TelEsitleyici.yeniUuid() : t.kod;
    final taban = _cihazlar!.taban;
    // Telefon bu bilgisayarla olan anlaşmayı unuttuysa burası da unutur; tek taraf hatırlarsa kayıt eksik kalır.
    if (!kendi || j['taban'] != taban) await _sirayla(() => _e!.unut(t.cihaz));
    await _cihazlar!.ekle(t.cihaz, yeni, _ip(r));
    _sinir.sifirla();
    eslesen++;
    _koduYenile();
    t.telefonPro = r.headers.value('x-tel-pro') == '1';
    t.bitir('eslesti');
    // Telefon, bilgisayar Pro ise "telefonda da Pro ister misiniz?" diye sorar.
    await _yaz(r, 200, {'ad': ad, 'pro': _s!.isPro, if (kendi) 'anahtar': yeni, if (kendi) 'taban': taban});
  }

  List<String> _farkli(Map<String, dynamic> j) => profilFarki(
    telefonda: {'ad': '${j['kisi'] ?? ''}', 'ofis': '${j['ofis'] ?? ''}', 'telefon': '${j['tel'] ?? ''}'},
    bilgisayarda: {'ad': _s!.adSoyad, 'ofis': _s!.ofis, 'telefon': _s!.telefon},
  );

  Future<Map<String, dynamic>> _govde(HttpRequest r, {int? sinir}) async {
    var n = 0;
    final metin = await utf8.decoder.bind(sinir == null ? r : r.map((b) {
      if ((n += b.length) > sinir) throw const FormatException('istek çok uzun');
      return b;
    })).join();
    if (metin.isEmpty) return {};
    final j = jsonDecode(metin);
    return j is Map ? Map<String, dynamic>.from(j) : {};
  }

  Future<void> _istek(HttpRequest r) async {
    Gunluk.yaz('GELEN telefon ${r.method} ${r.uri.path} ← ${r.connectionInfo?.remoteAddress.address ?? '?'}');
    try {
      final yol = r.uri.path;
      if (yol == '/tel/durum') {
        final o = r.uri.queryParameters['o'];
        final ozet =
            o != null && _ozetTanir(o)
                ? o
                : (o == null ? _cihazlar?.eskiTelefonOzeti(_ip(r)) : null) ?? TelSabit.anahtarOzeti(_kod.kod);
        return await _yaz(r, hazir ? 200 : 503, {'ozet': ozet, 'ad': ad, 'surum': 2, 'sira': _degisim});
      }
      if (r.method == 'POST' && yol == '/tel/tanis') return await _tanis(r);
      if (r.method == 'POST' && yol == '/tel/esle') return await _esle(r);
      if (r.method == 'POST' && yol == '/tel/iptal') {
        _talebi(r, await _govde(r, sinir: 8192))?.bitir('iptal');
        return await _yaz(r, 200);
      }
      if (!await _yetkili(r)) return;
      final cihaz = _baslik(r, 'x-tel-cihaz');
      if (yol == '/tel/esitle' && r.method == 'POST') {
        final j = await _govde(r);
        // Eşleştikten sonra bilgiler değiştiyse eşitleme durur ve program kilitlenir; düzelince
        // kendiliğinden sürer. Telefon 30 saniyede bir denediği için aynı fark bir kez kilitler
        // (şifreyle açıp bilgiyi düzeltebilsin).
        final farkli = j.containsKey('kisi') ? _farkli(j) : const <String>[];
        if (farkli.isNotEmpty) {
          Gunluk.yaz('EŞİTLEME durdu: farklı ${farkli.join(',')}');
          final fark = '$cihaz|${j['kisi']}|${j['ofis']}|${j['tel']}|${_s!.adSoyad}|${_s!.ofis}|${_s!.telefon}';
          if (fark != _sonFark) kilit.value = DateTime.now();
          _sonFark = fark;
          return await _yaz(r, 403, {'hata': 'farkli', 'alanlar': farkli});
        }
        _sonFark = null;
        return await _yaz(r, 200, await _sirayla(() async {
          _telefonEsitliyor = true;
          try {
            return await _esitle(cihaz, j);
          } finally {
            _telefonEsitliyor = false;
          }
        }));
      }
      if (yol == '/tel/onay' && r.method == 'POST') {
        final j = await _govde(r);
        await _sirayla(
          () => _e!.onayla(cihaz, [
            for (final x in j['onay'] as List? ?? const [])
              (uuid: (x as Map)['uuid'] as String, ozet: x['ozet'] as String),
          ]),
        );
        return await _yaz(r, 200);
      }
      if (yol.startsWith('/tel/medya/')) {
        final ad = Uri.decodeComponent(yol.substring('/tel/medya/'.length));
        if (!TelEsitleyici.guvenliAd(ad)) return await _yaz(r, 400);
        final f = File(p.join((await FotoDeposu.klasor()).path, ad));
        if (r.method == 'GET') {
          if (!await f.exists()) return await _yaz(r, 404);
          r.response.headers.contentType = ContentType.binary;
          r.response.contentLength = await f.length();
          await r.response.addStream(f.openRead());
          return await r.response.close();
        }
        if (r.method == 'PUT') {
          final gecici = File('${f.path}.geliyor');
          try {
            final yaz = gecici.openWrite();
            await yaz.addStream(r);
            await yaz.close();
            await gecici.rename(f.path);
          } catch (e) {
            Gunluk.yaz('TELEFON medya yazılamadı ${f.path} HATA $e');
            try {
              if (await gecici.exists()) await gecici.delete();
            } catch (_) {}
            rethrow;
          }
          Gunluk.yaz('TELEFON medya geldi $ad');
          FotoDeposu.geldi();
          return await _yaz(r, 200);
        }
      }
      await _yaz(r, 404);
    } catch (e, st) {
      Gunluk.yaz('TELEFON ${r.method} ${r.uri.path} HATA $e\n${'$st'.split('\n').take(4).join('\n')}');
      try {
        await _yaz(r, 500);
      } catch (_) {}
    }
  }

  Future<Map<String, Object?>> _esitle(String cihaz, Map<String, dynamic> j) async {
    final s = _s!, e = _e!;
    final gelen = [
      for (final x in j['degisimler'] as List? ?? const []) TelDegisim.fromJson(Map<String, dynamic>.from(x as Map)),
    ];
    final benim = await e.bekleyenler(cihaz);
    final (uygula, gonder) = TelEsitleyici.coz(gelen, benim);
    // İki tarafta aynı hâle gelmiş kayıtlar: artık anlaşılmış sayılır.
    final g = {for (final d in gelen) d.uuid: d};
    await e.onayla(cihaz, [
      for (final d in benim)
        if (g[d.uuid]?.ozet == d.ozet) (uuid: d.uuid, ozet: d.ozet),
    ]);
    // Ofis ağındaysa yazmalar ofise de gider; randevu çakışma sorusu telefondan gelende sorulmaz.
    final uygulanan = await e.uygula(cihaz, uygula, sarmala: (yaz) => AgMotor.ornek.sessizce(yaz));
    final klasor = await FotoDeposu.klasor();
    final telefonda = (j['medya'] as List? ?? const []).cast<String>().toSet();
    final eksik = <String>[
      for (final ad in telefonda)
        if (TelEsitleyici.guvenliAd(ad) && !await File(p.join(klasor.path, ad)).exists()) ad,
    ];
    // Profil resmi: hangi tarafta daha yeni değiştiyse o geçer (dosyası medya gibi taşınır).
    final p0 = Map<String, dynamic>.from(j['profil'] as Map? ?? const {});
    final telFoto = '${p0['foto'] ?? ''}', telZaman = (p0['zaman'] as num?)?.toInt() ?? 0;
    final pcFoto = s.ayar['profil_foto'] ?? '';
    final pcKayitli = int.tryParse(s.ayar['profil_foto_zaman'] ?? '') ?? 0;
    // Değişme zamanı kayıtlı değilse (eski sürüm) resim dosyasının tarihi kullanılır.
    final pcZaman = pcKayitli > 0 ? pcKayitli : await TelEsitleyici.dosyaZamani(klasor.path, pcFoto);
    Map<String, Object?>? profil;
    if (j.containsKey('profil') && (telFoto.isEmpty || TelEsitleyici.guvenliAd(telFoto))) {
      switch (profilResmiKazanan(telFoto: telFoto, telZaman: telZaman, pcFoto: pcFoto, pcZaman: pcZaman)) {
        case 'tel':
          await s.setAyar('profil_foto', telFoto);
          await s.setAyar('profil_foto_zaman', '$telZaman');
          // Zamanı bilinmeyen (eski sürümden kalma) resmin dosyası silinmez.
          if (pcFoto.isNotEmpty && pcFoto != telFoto && pcKayitli > 0) await FotoDeposu.sil(pcFoto);
          if (telFoto.isNotEmpty && !await File(p.join(klasor.path, telFoto)).exists() && !eksik.contains(telFoto)) {
            eksik.add(telFoto);
          }
        case 'pc':
          profil = {'foto': pcFoto, 'zaman': pcZaman};
      }
    }
    if (eksik.isNotEmpty) Gunluk.yaz('TELEFON medya bekleniyor: ${eksik.length} dosya');
    if (uygulanan.isNotEmpty) await s.load();
    // Bu telefondan gelen değişikliği öteki telefon da hemen alsın.
    if (uygulanan.isNotEmpty) _degisim++;
    await s.setAyar('tel_son', DateTime.now().toIso8601String());
    if (uygulanan.isNotEmpty || gonder.isNotEmpty) bildirim.value = (uygulanan.length, gonder.length);
    notifyListeners();
    return {
      'degisimler': [for (final d in gonder) d.toJson()],
      'eksik': eksik,
      'sira': _degisim,
      if (profil != null) 'profil': profil,
    };
  }
}

/// Bir telefonun eşleşme isteği. Durum: bekliyor → (pc_onay | tel_onay) → eslesti | reddedildi | iptal.
class EslesmeTalebi {
  EslesmeTalebi({
    required this.id,
    required this.cihaz,
    required this.kisi,
    required this.ofis,
    required this.telefon,
    required this.ip,
    required String yetki,
    this.kod = '',
  }) : yetki4 = son4(yetki) {
    // Telefon onaylamadan bırakırsa istek açıkta kalmaz.
    _saat = Timer(omur, () {
      if (durum.value != 'tel_onay') bitir('iptal');
    });
  }

  static const omur = Duration(minutes: 3);
  late final Timer _saat;

  /// İsteğin başladığı karekod anahtarı.
  final String kod;

  final String id, cihaz, kisi, ofis, telefon, ip, yetki4;
  final durum = ValueNotifier<String>('bekliyor');
  final karar = Completer<bool>();

  /// Eşleşen telefon Pro mu (eşleşme sonunda "bilgisayarda da Pro ister misiniz?" sorusu için).
  bool telefonPro = false;

  static String son4(String yetki) {
    final t = yetki.trim();
    return t.length <= 4 ? t : '••••${t.substring(t.length - 4)}';
  }

  bool get bitti => const ['eslesti', 'reddedildi', 'iptal'].contains(durum.value);

  void telefonOnayladi() {
    if (bitti) return;
    durum.value = karar.isCompleted ? durum.value : 'tel_onay';
  }

  /// Bilgisayardaki düğmeler.
  void bilgisayarKarari(bool evet) {
    if (bitti || karar.isCompleted) return;
    if (!evet) {
      _saat.cancel();
      durum.value = 'reddedildi';
    }
    if (evet && durum.value == 'bekliyor') durum.value = 'pc_onay';
    karar.complete(evet);
  }

  void bitir(String son) {
    if (bitti) return;
    _saat.cancel();
    if (!karar.isCompleted) karar.complete(false);
    durum.value = son;
  }
}
