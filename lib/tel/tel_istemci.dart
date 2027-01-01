import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
import 'package:path/path.dart' as p;

import '../app_state.dart';
import '../foto.dart';
import '../gunluk.dart';
import 'tel_esitleyici.dart';
import 'tel_sertifika.dart';
import '../magaza.dart';

/// Telefon tarafı: bilgisayardaki karekodu taratınca o bilgisayarla eşleşir, sonra aynı
/// Wi-Fi'deyken birebir tam eşitler. Eşleşmemişse hiçbir şey çalışmaz.
class TelIstemci extends ChangeNotifier {
  TelIstemci._();
  static final ornek = TelIstemci._();

  static const _cihaz = 'pc';

  AppState? _s;
  TelEsitleyici? _e;
  Timer? _saat, _gecikme, _yoklama;
  AppLifecycleListener? _donus;
  bool _calisiyor = false, _tekrar = false;
  Completer<void>? _bitis;

  /// yok | bagli | cevrimdisi | yetkisiz
  String durum = 'yok';
  bool esitleniyor = false;
  int bekleyen = 0;

  /// Son eşleşmede bilgisayar Pro muydu ("telefonda da Pro ister misiniz?" sorusu için).
  bool pcPro = false;

  /// Bilgisayardan toplu silme geldi; kullanıcı karar verene kadar hiçbir şey uygulanmaz ve eşitleme durur.
  TopluSilme? silmeOnayi;
  int _onaylananSilme = 0;

  /// Son eşleşme denemesinde bilgisayardakinden farklı çıkan profil alanları (ad, ofis, telefon).
  List<String> farkliAlanlar = const [];

  Map<String, String> get _ayar => _s?.ayar ?? const {};
  bool get eslesti => (_ayar['tel_pc_anahtar'] ?? '').isNotEmpty;
  String get _iz => _ayar['tel_pc_iz'] ?? '';

  /// Şifresiz bağlantı döneminden kalma eşleşme: karekod yeniden taratılana kadar hiçbir şey gönderilmez.
  bool get yenilenmeli => eslesti && _iz.isEmpty;
  String get pcAd => _ayar['tel_pc_ad'] ?? '';
  DateTime? get sonEsitleme => DateTime.tryParse(_ayar['tel_son'] ?? '');

  /// Uygulama açılınca bir kez çağrılır. Eşleşme yoksa yalnızca tabloları hazırlar.
  Future<void> baslat(AppState s) async {
    if (kIsWeb) return;
    _s = s;
    _e = TelEsitleyici(s.db);
    await _e!.kur();
    s.addListener(_degisti);
    _saat?.cancel();
    _saat = Timer.periodic(const Duration(seconds: 30), (_) => esitle());
    // Uygulamaya dönülünce beklemeden eşitlenir.
    _donus?.dispose();
    _donus = AppLifecycleListener(onResume: () => unawaited(esitle()));
    _yoklama?.cancel();
    _yoklama = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(yokla()));
    if (eslesti) unawaited(esitle());
  }

  /// Bilgisayarın son eşitlemede bildirdiği değişiklik sayacı; eski program bildirmez (null).
  Object? _pcSira;
  String _ag = '';
  bool _yokluyor = false;

  /// Uygulama ekrandayken 5 saniyede bir: ağ değiştiyse (Wi-Fi'ye girildi) ya da bilgisayarda bir şey
  /// değiştiyse hemen eşitler. Kayıtlara bakmaz, bilgisayara yalnızca küçük bir durum sorusu gider.
  @visibleForTesting
  Future<void> yokla() async {
    if (!eslesti || yenilenmeli || _calisiyor || _yokluyor || silmeOnayi != null) return;
    final hal = WidgetsBinding.instance.lifecycleState;
    if (hal != null && hal != AppLifecycleState.resumed) return;
    _yokluyor = true;
    try {
      final ag = [
        for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4))
          for (final a in n.addresses) a.address,
      ]..sort();
      final yeniAg = ag.join(','), degisti = _ag.isNotEmpty && yeniAg != _ag;
      _ag = yeniAg.isEmpty ? '-' : yeniAg;
      if (degisti && yeniAg.isNotEmpty) return await esitle();
      if (durum != 'bagli' || _pcSira == null) return;
      final anahtar = _ayar['tel_pc_anahtar'] ?? '';
      final r = await _istek(_ayar['tel_pc_adres'] ?? '', 'GET', _durumYolu(anahtar),
          basliklar: const {}, sure: const Duration(seconds: 2), sessiz: true);
      if (r.$1 == 200 && r.$2['ozet'] == TelSabit.anahtarOzeti(anahtar) && r.$2['sira'] != null && r.$2['sira'] != _pcSira) {
        await esitle();
      }
    } catch (_) {
      // Ağ bilgisi okunamadı: 30 saniyelik eşitleme sürer.
    } finally {
      _yokluyor = false;
    }
  }

  /// Testler: zamanlayıcıyı ve dinleyiciyi kapatır.
  @visibleForTesting
  void dinlemeyiBirak() {
    _saat?.cancel();
    _gecikme?.cancel();
    _yoklama?.cancel();
    _donus?.dispose();
    _donus = null;
    _s?.removeListener(_degisti);
  }

  void _degisti() {
    if (!eslesti || _calisiyor) return;
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(seconds: 3), esitle);
  }

  Map<String, String> get _basliklar => {
    'x-tel-anahtar': _ayar['tel_pc_anahtar'] ?? '',
    'x-tel-yetki': _s?.yetkiNo.trim() ?? '',
    'x-tel-cihaz': _ayar['tel_cihaz'] ?? '',
    // Bilgisayar, telefon Pro ise "bilgisayarda da Pro ister misiniz?" diye sorar.
    'x-tel-pro': (_s?.isPro ?? false) ? '1' : '0',
    'content-type': 'application/json; charset=utf-8',
  };

  Future<(int, Map<String, dynamic>)> _istek(
    String adres,
    String yontem,
    String yol, {
    Object? json,
    Map<String, String>? basliklar,
    String? iz,
    Duration sure = const Duration(seconds: 20),
    bool sessiz = false,
  }) async {
    final c = TelSertifika.istemci(iz ?? _iz)..connectionTimeout = const Duration(seconds: 3);
    final sw = Stopwatch()..start();
    try {
      final r = await c.openUrl(yontem, Uri.parse('https://$adres$yol')).timeout(sure);
      (basliklar ?? _basliklar).forEach(r.headers.set);
      if (json != null) r.add(utf8.encode(jsonEncode(json)));
      final y = await r.close().timeout(const Duration(minutes: 3));
      final metin = await y.transform(utf8.decoder).join();
      Map<String, dynamic> j = {};
      try {
        final x = jsonDecode(metin);
        if (x is Map) j = Map<String, dynamic>.from(x);
      } catch (_) {}
      if (!sessiz) Gunluk.ag(yontem, 'https://$adres$yol', sw, durum: y.statusCode);
      return (y.statusCode, j);
    } catch (e) {
      if (!sessiz) Gunluk.ag(yontem, 'https://$adres$yol', sw, hata: e);
      return (0, <String, dynamic>{});
    } finally {
      c.close(force: true);
    }
  }

  /// Bilgisayara hangi anahtarla arandığı söylenir (özeti; anahtarın kendisi gitmez). Eski program bunu yok sayar.
  static String _durumYolu(String anahtar) => '/tel/durum?o=${TelSabit.anahtarOzeti(anahtar)}';
  bool _suresiDoldu = false;

  /// Eşleştirme bilgisayarda durduysa kaç dakika sonra açılacağı.
  int bekleDk = 0;

  /// iPhone'da ağın tamamına yayın Apple'ın özel iznini ister; aynı ağdaki adreslere tek tek sorulur.
  static List<String> _agdakiler(List<String> adresler) {
    final aglar = <String>{};
    for (final a in adresler) {
      final p = a.split(':').first.split('.');
      if (p.length == 4) aglar.add(p.take(3).join('.'));
    }
    return [for (final a in aglar.take(3)) for (var i = 1; i < 255; i++) '$a.$i'];
  }

  /// Ağda karekoddaki bilgisayarı arar (adres değişmiş olabilir).
  Future<String?> _bul(String anahtar, String iz, List<String> adayAdresler, {int denemeSayisi = 1}) async {
    _suresiDoldu = false;
    // iPhone ilk bağlantıda "yerel ağ" iznini sorar; soru ekrandayken istek başarısız olur, bu yüzden yeniden denenir.
    for (var tur = 0; tur < (kApple ? denemeSayisi : 1); tur++) {
      if (tur > 0) await Future<void>.delayed(const Duration(seconds: 2));
      for (final a in adayAdresler) {
        if (a.isEmpty) continue;
        final r = await _istek(a, 'GET', _durumYolu(anahtar), basliklar: const {}, iz: iz, sure: const Duration(seconds: 2));
        if (r.$1 == 200 && r.$2['ozet'] == TelSabit.anahtarOzeti(anahtar)) return a;
        // Sertifikası tutan bilgisayar cevap verdi ama bu anahtarı artık tanımıyor.
        if (r.$1 == 200 && r.$2['surum'] == 2) _suresiDoldu = true;
      }
    }
    if (_suresiDoldu) return null;
    RawDatagramSocket? s;
    String? bulunan;
    try {
      s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      final ozet = TelSabit.anahtarOzeti(anahtar);
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s?.receive();
        if (d == null) return;
        final parca = utf8.decode(d.data, allowMalformed: true).split('|');
        if (parca.length >= 3 && parca[0] == TelSabit.cevapMesaji && parca[1] == ozet) {
          bulunan = '${d.address.address}:${parca[2]}';
        }
      }, onError: (_) {});
      final mesaj = utf8.encode('${TelSabit.araMesaji}|$ozet');
      for (var i = 0; i < 4 && bulunan == null; i++) {
        for (final hedef in kApple ? _agdakiler(adayAdresler) : const ['255.255.255.255']) {
          s.send(mesaj, InternetAddress(hedef), TelSabit.udpPort);
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } catch (_) {
    } finally {
      s?.close();
    }
    return bulunan;
  }

  /// Süren eşleşme: 1. adımda bilgisayardan gelen bilgiler, 2. adım onayı için saklanır.
  ({String adres, String anahtar, String iz, List<String> adresler, String talep, String karekodAd})? _bekleyen;

  /// Telefonun marka, model ve Android sürümü (bilgisayarda gösterilir).
  static Future<String> telefonAdi() async {
    try {
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        final marka = a.manufacturer.isEmpty ? '' : '${a.manufacturer[0].toUpperCase()}${a.manufacturer.substring(1)} ';
        return '$marka${a.model} · Android ${a.version.release}';
      }
      if (Platform.isIOS) {
        final i = await DeviceInfoPlugin().iosInfo;
        return '${i.utsname.machine} · iOS ${i.systemVersion}';
      }
    } catch (_) {}
    return Platform.operatingSystem;
  }

  /// 1. adım: karekoddaki bilgisayara bağlanır ve kendini tanıtır. Bilgisayarda onay penceresi
  /// açılır. Dönen: (hata, bilgisayar bilgileri). Hata: 'gecersiz' | 'sifresiz' | 'ulasilamadi' | 'eskidi' | 'bekle' | 'yetkisiz' | 'yetki_yok'.
  Future<(String?, Map<String, String>?)> tanis(String karekod) async {
    final s = _s;
    if (s == null) return ('ulasilamadi', null);
    final u = TelSabit.coz(karekod);
    if (u == null) return ('gecersiz', null);
    // Bilgisayardaki program eski: bağlantısı şifresiz, bağlanılmaz.
    if (u.containsKey('k')) return ('sifresiz', null);
    final anahtar = u['k2'] ?? '', iz = u['f'] ?? '';
    if (anahtar.length < 16 || iz.length < 22) return ('gecersiz', null);
    if (s.yetkiNo.trim().isEmpty) return ('yetki_yok', null);
    final port = u['p'] ?? '${TelSabit.port}';
    final adresler = [
      for (final a in (u['a'] ?? '').split(','))
        if (TelSabit.yerelAdres('$a:$port')) '$a:$port',
    ];
    final adres = await _bul(anahtar, iz, adresler, denemeSayisi: 4);
    if (adres == null) return (_suresiDoldu ? 'eskidi' : 'ulasilamadi', null);
    if ((s.ayar['tel_cihaz'] ?? '').isEmpty) await s.setAyar('tel_cihaz', TelEsitleyici.yeniUuid());
    final r = await _istek(
      adres,
      'POST',
      '/tel/tanis',
      json: {'kisi': s.adSoyad, 'ofis': s.ofis, 'tel': s.telefon, 'telefon': await telefonAdi()},
      basliklar: {..._basliklar, 'x-tel-anahtar': anahtar},
      iz: iz,
    );
    if (r.$1 == 403) {
      farkliAlanlar = [for (final a in r.$2['alanlar'] as List? ?? const []) '$a'];
      durum = 'yetkisiz';
      notifyListeners();
      return ('yetkisiz', null);
    }
    if (r.$1 == 429) {
      bekleDk = (((r.$2['saniye'] as num?) ?? 60) / 60).ceil();
      return ('bekle', null);
    }
    if (r.$1 == 401) return ('eskidi', null);
    if (r.$1 != 200 || r.$2['talep'] is! String) return ('ulasilamadi', null);
    _bekleyen = (
      adres: adres,
      anahtar: anahtar,
      iz: iz,
      adresler: adresler,
      talep: r.$2['talep'] as String,
      karekodAd: u['c'] ?? '',
    );
    return (
      null,
      {
        'ad': '${r.$2['ad'] ?? u['c'] ?? ''}',
        'kisi': '${r.$2['kisi'] ?? ''}',
        'ofis': '${r.$2['ofis'] ?? ''}',
        'yetki': '${r.$2['yetki'] ?? ''}',
        'ag': adres.split(':').first,
      },
    );
  }

  /// 2. adım: telefonda "Eşleştir"e basıldı; bilgisayarın da onaylaması beklenir.
  /// Dönen: null (eşleşti) | 'reddedildi' | 'ulasilamadi'.
  Future<String?> onayla() async {
    final s = _s, b = _bekleyen;
    if (s == null || b == null) return 'ulasilamadi';
    final eskiAnahtar = s.ayar['tel_pc_anahtar'] ?? '', kayitli = s.ayar['tel_pc_taban'] ?? '';
    final onceki = kayitli.isNotEmpty || eskiAnahtar.isEmpty ? kayitli : TelSabit.taban(eskiAnahtar);
    final r = await _istek(
      b.adres,
      'POST',
      '/tel/esle',
      // Telefon kendi anahtarını ister; [onceki] bu telefonun hatırladığı eşleşme dönemidir.
      json: {'talep': b.talep, 'kendi': true, 'taban': onceki},
      basliklar: {..._basliklar, 'x-tel-anahtar': b.anahtar},
      iz: b.iz,
    );
    _bekleyen = null;
    if (r.$1 == 409) return 'reddedildi';
    if (r.$1 != 200) return 'ulasilamadi';
    // Başka bir bilgisayardan bu bilgisayara geçiliyorsa eski anlaşma özetleri unutulur.
    // Eski program kendi anahtarını vermez; orada karekodun anahtarı sabittir ve telefonda o saklanır.
    final verilen = '${r.$2['anahtar'] ?? ''}';
    final anahtar = verilen.length >= 32 ? verilen : b.anahtar;
    final taban = verilen.length >= 32 ? '${r.$2['taban'] ?? ''}' : TelSabit.taban(b.anahtar);
    if (taban != onceki) await _e!.unut(_cihaz);
    await s.setAyar('tel_pc_taban', taban);
    await s.setAyar('tel_pc_iz', b.iz);
    await s.setAyar('tel_pc_anahtar', anahtar);
    await s.setAyar('tel_pc_ad', (r.$2['ad'] as String?) ?? b.karekodAd);
    await s.setAyar('tel_pc_adres', b.adres);
    await s.setAyar('tel_pc_adresler', b.adresler.join(','));
    pcPro = r.$2['pro'] == true;
    durum = 'bagli';
    notifyListeners();
    unawaited(esitle());
    return null;
  }

  /// Telefonda "Vazgeç": bilgisayardaki pencere de kapanır.
  Future<void> vazgec() async {
    final b = _bekleyen;
    _bekleyen = null;
    if (b == null) return;
    await _istek(b.adres, 'POST', '/tel/iptal', json: {'talep': b.talep}, basliklar: {..._basliklar, 'x-tel-anahtar': b.anahtar}, iz: b.iz);
  }

  /// Son 24 saatte bilgisayardan gelip sorulmadan uygulanan silmelerin zamanları.
  List<int> _sonSilmeler() {
    final simdi = DateTime.now().millisecondsSinceEpoch;
    return [
      for (final x in (_ayar['tel_silinen'] ?? '').split(','))
        if (int.tryParse(x) case final z? when (simdi - z).abs() < const Duration(hours: 24).inMilliseconds) z,
    ];
  }

  /// Toplu silme sorusu "telefondan da sil" ile yanıtlandı.
  Future<void> silmeyiOnayla() async {
    _onaylananSilme = silmeOnayi?.toplam ?? 0;
    silmeOnayi = null;
    await esitle();
  }

  /// Toplu silme sorusu "telefonda kalsın" ile yanıtlandı: kayıtlar durur, eşleşme kalkar.
  Future<void> silmeyiReddet() async {
    await _e?.sahiplen();
    await kaldir();
  }

  Future<void> kaldir() async {
    final s = _s;
    if (s == null) return;
    silmeOnayi = null;
    _onaylananSilme = 0;
    await _e?.unut(_cihaz);
    for (final k in ['tel_pc_anahtar', 'tel_pc_taban', 'tel_pc_iz', 'tel_pc_ad', 'tel_pc_adres', 'tel_pc_adresler', 'tel_son', 'tel_silinen']) {
      await s.setAyar(k, '');
    }
    durum = 'yok';
    bekleyen = 0;
    notifyListeners();
  }

  /// Bir eşitleme turu. Bilgisayara ulaşılamazsa sessizce bekler.
  Future<void> esitle() async {
    if (!eslesti || yenilenmeli || _s == null || _e == null || silmeOnayi != null) return;
    if (_calisiyor) {
      _tekrar = true;
      return _bitis?.future;
    }
    _calisiyor = true;
    Gunluk.yaz('EŞİTLEME başladı');
    final bitis = _bitis = Completer<void>();
    try {
      do {
        _tekrar = false;
        await _birTur();
      } while (_tekrar);
    } catch (e, st) {
      Gunluk.yaz('EŞİTLEME HATA $e\n${'$st'.split('\n').take(4).join('\n')}');
    } finally {
      _calisiyor = false;
      esitleniyor = false;
      notifyListeners();
      bitis.complete();
    }
  }

  Future<void> _birTur() async {
    final s = _s!, e = _e!;
    final giden = await e.bekleyenler(_cihaz);
    bekleyen = giden.length;
    var adres = _ayar['tel_pc_adres'] ?? '';
    var r =
        adres.isEmpty
            ? (0, <String, dynamic>{})
            : await _istek(adres, 'GET', _durumYolu(_ayar['tel_pc_anahtar'] ?? ''), basliklar: const {}, sure: const Duration(seconds: 2));
    if (r.$1 != 200 || r.$2['ozet'] != TelSabit.anahtarOzeti(_ayar['tel_pc_anahtar'] ?? '')) {
      final yeni = await _bul(_ayar['tel_pc_anahtar'] ?? '', _iz, (_ayar['tel_pc_adresler'] ?? '').split(','));
      if (yeni == null) {
        durum = 'cevrimdisi';
        notifyListeners();
        return;
      }
      adres = yeni;
      await s.setAyar('tel_pc_adres', adres);
    }
    esitleniyor = true;
    notifyListeners();
    final klasor = await FotoDeposu.klasor();
    final foto = _ayar['profil_foto'] ?? '';
    // Değişme zamanı kayıtlı değilse (eski sürüm) resim dosyasının tarihi kullanılır.
    var fotoZaman = int.tryParse(_ayar['profil_foto_zaman'] ?? '') ?? 0;
    if (fotoZaman == 0) fotoZaman = await TelEsitleyici.dosyaZamani(klasor.path, foto);
    final bende = <String>[
      for (final ad in [...await e.medyaAdlari(), if (foto.isNotEmpty) foto])
        if (await File(p.join(klasor.path, ad)).exists()) ad,
    ];
    r = await _istek(
      adres,
      'POST',
      '/tel/esitle',
      json: {
        'degisimler': [for (final d in giden) d.toJson()],
        'medya': bende,
        'kisi': s.adSoyad,
        'ofis': s.ofis,
        'tel': s.telefon,
        // Profil resmi: daha yeni değişen taraf kazanır (bilgisayar karar verir).
        'profil': {'foto': foto, 'zaman': fotoZaman},
      },
    );
    if (r.$1 == 403) {
      // Yetki numarası ya da profil bilgileri eşleşmiyor: hiçbir veri eşitlenmez.
      farkliAlanlar = [for (final a in r.$2['alanlar'] as List? ?? const []) '$a'];
      durum = 'yetkisiz';
      return;
    }
    if (r.$1 != 200) {
      durum = 'cevrimdisi';
      return;
    }
    durum = 'bagli';
    _pcSira = r.$2['sira'];
    final gelen = [
      for (final x in r.$2['degisimler'] as List? ?? const []) TelDegisim.fromJson(Map<String, dynamic>.from(x as Map)),
    ];
    final toplu = await e.silinecekler(gelen);
    final sonSilmeler = _sonSilmeler();
    if (toplu.toplam > _onaylananSilme && await e.silmeSorulmali(toplu, onceki: sonSilmeler.length)) {
      Gunluk.yaz('EŞİTLEME durdu: toplu silme onayı bekleniyor (${toplu.toplam})');
      silmeOnayi = toplu;
      return;
    }
    if (toplu.toplam > 0) {
      // Kullanıcının onayladığı silmeden sonra sayaç sıfırdan başlar.
      final simdi = DateTime.now().millisecondsSinceEpoch;
      await s.setAyar(
          'tel_silinen', _onaylananSilme > 0 ? '' : [...sonSilmeler, for (var i = 0; i < toplu.toplam; i++) simdi].join(','));
    }
    _onaylananSilme = 0;
    final ezilen = {for (final d in gelen) d.uuid};
    await e.onayla(_cihaz, [
      for (final d in giden)
        if (!ezilen.contains(d.uuid)) (uuid: d.uuid, ozet: d.ozet),
    ]);
    final uygulanan = await e.uygula(_cihaz, gelen);
    if (uygulanan.isNotEmpty) {
      await _istek(
        adres,
        'POST',
        '/tel/onay',
        json: {
          'onay': [
            for (final d in uygulanan) {'uuid': d.uuid, 'ozet': d.ozet},
          ],
        },
      );
    }
    // Bilgisayarda olmayan dosyaları gönder, bizde olmayanları al.
    for (final ad in (r.$2['eksik'] as List? ?? const []).cast<String>()) {
      if (!TelEsitleyici.guvenliAd(ad)) continue;
      final f = File(p.join(klasor.path, ad));
      if (await f.exists()) await _yukle(adres, ad, f);
    }
    var alinan = 0;
    for (final ad in await e.medyaAdlari()) {
      final f = File(p.join(klasor.path, ad));
      if (await f.exists()) continue;
      await _indir(adres, ad, f);
      if (await f.exists()) alinan++;
    }
    // Fotoğraf kaydından sonra gelmiş olabilir: ekrandaki boş kutular yeniden çizilir.
    if (alinan > 0) FotoDeposu.geldi();
    final profil = r.$2['profil'];
    if (profil is Map) {
      final yeni = '${profil['foto'] ?? ''}';
      if (yeni.isEmpty || TelEsitleyici.guvenliAd(yeni)) {
        final f = File(p.join(klasor.path, yeni));
        if (yeni.isNotEmpty && !await f.exists()) await _indir(adres, yeni, f);
        // İndirilemediyse değiştirilmez; sonraki eşitlemede yeniden denenir.
        if (yeni.isEmpty || await f.exists()) {
          await s.setAyar('profil_foto', yeni);
          await s.setAyar('profil_foto_zaman', '${profil['zaman'] ?? 0}');
          if (foto.isNotEmpty && foto != yeni) await FotoDeposu.sil(foto);
        }
      }
    }
    if (uygulanan.isNotEmpty) await s.load();
    bekleyen = 0;
    await s.setAyar('tel_son', DateTime.now().toIso8601String());
  }

  Future<void> _yukle(String adres, String ad, File f) async {
    final c = TelSertifika.istemci(_iz)..connectionTimeout = const Duration(seconds: 3);
    try {
      final r = await c.openUrl('PUT', Uri.parse('https://$adres/tel/medya/${Uri.encodeComponent(ad)}'));
      _basliklar.forEach(r.headers.set);
      r.headers.contentType = ContentType.binary;
      r.contentLength = await f.length();
      await r.addStream(f.openRead());
      final y = await r.close();
      await y.drain<void>();
      // Bilgisayar dosyayı yazamadıysa 200 dönmez; sonraki eşitlemede yeniden denenir.
      Gunluk.yaz(y.statusCode == 200 ? 'AĞ PUT medya $ad gönderildi' : 'AĞ PUT medya $ad HATA ${y.statusCode}: bilgisayar yazamadı');
    } catch (e) {
      Gunluk.yaz('AĞ PUT medya $ad HATA $e');
    } finally {
      c.close(force: true);
    }
  }

  Future<void> _indir(String adres, String ad, File f) async {
    final c = TelSertifika.istemci(_iz)..connectionTimeout = const Duration(seconds: 3);
    final gecici = File('${f.path}.indiriliyor');
    try {
      final r = await c.openUrl('GET', Uri.parse('https://$adres/tel/medya/${Uri.encodeComponent(ad)}'));
      _basliklar.forEach(r.headers.set);
      final y = await r.close();
      if (y.statusCode != 200) {
        await y.drain<void>();
        Gunluk.yaz('AĞ GET medya $ad HATA ${y.statusCode}');
        return;
      }
      await y.pipe(gecici.openWrite());
      await gecici.rename(f.path);
      Gunluk.yaz('AĞ GET medya $ad indirildi');
    } catch (e) {
      Gunluk.yaz('AĞ GET medya $ad HATA $e');
      if (await gecici.exists()) await gecici.delete();
    } finally {
      c.close(force: true);
    }
  }
}
