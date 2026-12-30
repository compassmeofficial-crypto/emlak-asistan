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

/// Bilgisayar tarafı: telefondaki Compass Pro bu bilgisayarın karekodunu taratınca bağlanır.
/// Yetki numarası tutmayan telefona hiçbir veri verilmez, ondan veri alınmaz ve program kilitlenir.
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

  /// Yetkisiz eşleşme denemesi olunca dolar; masaüstü kabuğu kilit ekranını açar.
  final kilit = ValueNotifier<DateTime?>(null);

  /// Süren eşleşme isteği: telefon bilgileri iki tarafta da gösterilir, iki taraf da onaylar.
  final talep = ValueNotifier<EslesmeTalebi?>(null);

  /// Son eşitlemenin özeti (gelen, giden); kısa bildirim için.
  final bildirim = ValueNotifier<(int, int)?>(null);

  Map<String, String> get _ayar => _s?.ayar ?? const {};
  String get anahtar => _ayar['tel_anahtar'] ?? '';
  String _iz = '';
  String get ad => Platform.localHostname;
  DateTime? get sonEsitleme => DateTime.tryParse(_ayar['tel_son'] ?? '');

  /// Karekod yalnızca profilde ad ve yetki numarası dolunca oluşur.
  bool get hazir => (_s?.adSoyad.trim().isNotEmpty ?? false) && (_s?.yetkiNo.trim().isNotEmpty ?? false);

  /// Telefonun kendi kamerasının açtığı karekod.
  String get karekod => TelSabit.karekod(anahtar: anahtar, iz: _iz, ad: ad, adresler: adresler, port: port);

  /// Kameradan açılmayı bilmeyen telefon sürümleri için, uygulama içinden okunan karekod.
  String get eskiKarekod =>
      TelSabit.eskiKarekod(anahtar: anahtar, iz: _iz, ad: ad, adresler: adresler, port: port);

  Future<void> baslat(AppState s) async {
    if (_s != null) return;
    _s = s;
    _e = TelEsitleyici(s.db);
    await _e!.kur();
    // Yeni kimlikle anahtar da değişir: eskisi şifresiz bağlantı döneminde ağda açık gitmiş olabilir,
    // telefon karekodu yeniden taratır.
    final (kimlik, yeni) = await kimlikGetir(s, 'tel');
    if (yeni || anahtar.isEmpty) await s.setAyar('tel_anahtar', TelEsitleyici.yeniUuid());
    _iz = kimlik.iz;
    adresler = await _adresler();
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
        if (parca.length >= 2 && parca[0] == TelSabit.araMesaji && parca[1] == TelSabit.anahtarOzeti(anahtar)) {
          _udp?.send(utf8.encode('${TelSabit.cevapMesaji}|${parca[1]}|$port'), d.address, d.port);
        }
      });
    } catch (_) {}
    // Değişiklik zamanları doğru kalsın diye kayıtlar arada bir taranır.
    _tarayici = Timer.periodic(const Duration(seconds: 30), (_) => _sirayla(() async => _e?.tara()));
    notifyListeners();
  }

  Future<void> durdur() async {
    _tarayici?.cancel();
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

  static Future<List<String>> _adresler() async {
    try {
      final l = await NetworkInterface.list(type: InternetAddressType.IPv4);
      // Yalnızca yerel ağ adresleri, en fazla 3 tane: sanal bağdaştırıcılar (VPN, Hyper-V) ve
      // otomatik adresler (169.254) karekodu büyütüp okunmaz hale getiriyordu.
      bool ozel(String a) {
        if (a.startsWith('192.168.') || a.startsWith('10.')) return true;
        final p = a.split('.');
        final b = p.length == 4 ? int.tryParse(p[1]) ?? 0 : 0;
        return a.startsWith('172.') && b >= 16 && b <= 31;
      }
      final hepsi = [
        for (final i in l)
          for (final a in i.addresses)
            if (!a.isLoopback && !a.address.startsWith('169.254.')) a.address,
      ];
      final yerel = hepsi.where(ozel).toList()..sort((x, y) => (y.startsWith('192.168.') ? 1 : 0) - (x.startsWith('192.168.') ? 1 : 0));
      return (yerel.isNotEmpty ? yerel : hepsi).take(3).toList();
    } catch (_) {
      return const [];
    }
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

  /// Anahtar (karekoddan) ve yetki numarası kontrolü. Yetki tutmazsa program kilitlenir.
  Future<bool> _yetkili(HttpRequest r) async {
    final s = _s;
    if (s == null || !hazir || r.headers.value('x-tel-anahtar') != anahtar) {
      await _yaz(r, 401, {'hata': 'anahtar'});
      return false;
    }
    final yetki = (r.headers.value('x-tel-yetki') ?? '').trim();
    if (yetki.isEmpty || yetki != s.yetkiNo.trim()) {
      kilit.value = DateTime.now();
      await _yaz(r, 403, {'hata': 'yetkisiz'});
      return false;
    }
    return true;
  }

  List<String> _farkli(Map<String, dynamic> j) => profilFarki(
    telefonda: {'ad': '${j['kisi'] ?? ''}', 'ofis': '${j['ofis'] ?? ''}', 'telefon': '${j['tel'] ?? ''}'},
    bilgisayarda: {'ad': _s!.adSoyad, 'ofis': _s!.ofis, 'telefon': _s!.telefon},
  );

  Future<Map<String, dynamic>> _govde(HttpRequest r) async {
    final metin = await utf8.decoder.bind(r).join();
    if (metin.isEmpty) return {};
    final j = jsonDecode(metin);
    return j is Map ? Map<String, dynamic>.from(j) : {};
  }

  Future<void> _istek(HttpRequest r) async {
    Gunluk.yaz('GELEN telefon ${r.method} ${r.uri.path} ← ${r.connectionInfo?.remoteAddress.address ?? '?'}');
    try {
      final yol = r.uri.path;
      if (yol == '/tel/durum') {
        return await _yaz(r, hazir ? 200 : 503, {'ozet': TelSabit.anahtarOzeti(anahtar), 'ad': ad});
      }
      if (!await _yetkili(r)) return;
      final cihaz = (r.headers.value('x-tel-cihaz') ?? '').trim();
      if (cihaz.isEmpty) return await _yaz(r, 400);
      if (yol == '/tel/tanis' && r.method == 'POST') {
        // 1. adım: telefon kendini tanıtır; bilgisayar penceresi açılır, telefona bilgisayarın
        // bilgileri döner.
        final j = await _govde(r);
        // Yetki numarasıyla birlikte ad soyad, şirket ve telefon da aynı olmalı (resim hariç).
        final farkli = _farkli(j);
        if (farkli.isNotEmpty) {
          Gunluk.yaz('EŞLEŞME reddedildi: farklı ${farkli.join(',')}');
          kilit.value = DateTime.now();
          return await _yaz(r, 403, {'hata': 'farkli', 'alanlar': farkli});
        }
        talep.value?.bitir('iptal');
        final t = EslesmeTalebi(
          id: TelEsitleyici.yeniUuid(),
          cihaz: cihaz,
          kisi: '${j['kisi'] ?? ''}',
          ofis: '${j['ofis'] ?? ''}',
          telefon: '${j['telefon'] ?? ''}',
          ip: r.connectionInfo?.remoteAddress.address ?? '',
          yetki: _s!.yetkiNo.trim(),
        );
        talep.value = t;
        return await _yaz(r, 200, {
          'talep': t.id,
          'ad': ad,
          'kisi': _s!.adSoyad,
          'ofis': _s!.ofis,
          'yetki': EslesmeTalebi.son4(_s!.yetkiNo),
        });
      }
      if (yol == '/tel/esle' && r.method == 'POST') {
        // 2. adım: telefonda "Eşleştir"e basıldı; bilgisayardaki onay beklenir (en fazla 90 sn).
        final j = await _govde(r);
        final t = talep.value;
        if (t == null || t.id != j['talep'] || t.cihaz != cihaz) return await _yaz(r, 409, {'hata': 'talep'});
        t.telefonOnayladi();
        final karar = await t.karar.future.timeout(const Duration(seconds: 90), onTimeout: () => false);
        if (!karar) {
          t.bitir(t.durum.value == 'reddedildi' ? 'reddedildi' : 'iptal');
          return await _yaz(r, 409, {'hata': t.durum.value});
        }
        t.telefonPro = r.headers.value('x-tel-pro') == '1';
        t.bitir('eslesti');
        // Telefon, bilgisayar Pro ise "telefonda da Pro ister misiniz?" diye sorar.
        return await _yaz(r, 200, {'ad': ad, 'pro': _s!.isPro});
      }
      if (yol == '/tel/iptal' && r.method == 'POST') {
        final j = await _govde(r);
        final t = talep.value;
        if (t != null && t.id == j['talep']) t.bitir('iptal');
        return await _yaz(r, 200);
      }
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
        return await _yaz(r, 200, await _sirayla(() => _esitle(cihaz, j)));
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
    await s.setAyar('tel_son', DateTime.now().toIso8601String());
    if (uygulanan.isNotEmpty || gonder.isNotEmpty) bildirim.value = (uygulanan.length, gonder.length);
    notifyListeners();
    return {
      'degisimler': [for (final d in gonder) d.toJson()],
      'eksik': eksik,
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
  }) : yetki4 = son4(yetki);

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
    if (!evet) durum.value = 'reddedildi';
    if (evet && durum.value == 'bekliyor') durum.value = 'pc_onay';
    karar.complete(evet);
  }

  void bitir(String son) {
    if (bitti) return;
    if (!karar.isCompleted) karar.complete(false);
    durum.value = son;
  }
}
