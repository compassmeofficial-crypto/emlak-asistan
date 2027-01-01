import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'gunluk.dart';

/// İnen harita dosyalarını telefonda saklar: aynı yer ikinci kez internet beklemez. Bağlantı da açık tutulur.
/// Küçük dosyalar paketler halinde Cloudflare'den gelir.
class HaritaOnbellek {
  HaritaOnbellek(
      {this.klasor,
      this.paketKok = kok,
      this.altKlasor = 'harita',
      this.dogrula = false,
      this.sinir = 100 * 1024 * 1024,
      this.omur = const Duration(days: 30)});

  /// 3D harita paketleri (tool/harita_paket.py).
  static const kok = 'https://harita.compasspro.com.tr';
  static final genel = HaritaOnbellek(sinir: haritaSiniri(bilgisayar));

  static bool get bilgisayar => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  /// Bilgisayarda bütün harita (693 MB) sığar: bir kez inen yer silinmez. Telefonda yer dardır.
  static int haritaSiniri(bool bilgisayar) => (bilgisayar ? 1024 : 100) * 1024 * 1024;

  /// Karne ve deniz manzarasının tamamı 165 MB.
  static int veriSiniri(bool bilgisayar) => (bilgisayar ? 250 : 40) * 1024 * 1024;

  /// Karne, deniz manzarası ve endeksler (tool/veri_paket.py). Başka yedeği yoktur: ulaşılamazsa "yok" değil, "bilinmiyor" denir.
  static const veriKok = 'https://veri.compasspro.com.tr';
  static HaritaOnbellek veri =
      HaritaOnbellek(paketKok: veriKok, altKlasor: 'veri', dogrula: true, sinir: veriSiniri(bilgisayar));

  final String altKlasor;

  /// true: sunucunun 404 cevabına ancak bilgi.json o bölümün yayında olduğunu söylüyorsa inanılır.
  final bool dogrula;

  /// Yalnızca testte verilir.
  final Directory? klasor;

  /// Paketlerin durduğu yer. [indir] adresi başka bir sunucudaysa (testler) paket yoksa dosya oradan istenir.
  final String paketKok;

  /// En çok yer (bayt); aşılınca en eski dosyalar silinir.
  final int sinir;

  /// Bundan eskisi yeniden indirilir; inemezse eskisi kullanılır.
  final Duration omur;

  HttpClient? _istemci;
  final _suren = <String, Future<(int, Uint8List?)>>{};
  Future<Directory?>? _yer;
  int _dolu = 0;
  bool _siliyor = false;

  /// Dosya sistemi yoksa ya da izin vermezse null: saklamadan çalışılır.
  Future<Directory?> _ac() => _yer ??= () async {
        try {
          final d = klasor ?? Directory('${(await getApplicationCacheDirectory().timeout(const Duration(seconds: 2))).path}/$altKlasor');
          await d.create(recursive: true);
          unawaited(_yerAc(d));
          return d;
        } catch (_) {
          return null;
        }
      }();

  String _ad(String adres) => (adres.startsWith(paketKok) ? adres.substring(paketKok.length + 1) : adres.substring(adres.indexOf('/tr/') + 1))
      .replaceAll('/', '_');

  /// (HTTP durumu, içerik); ulaşılamazsa durum 0.
  Future<(int, Uint8List?)> indir(String adres) async {
    final i = adres.indexOf('/arazi-veri/tr/');
    final yedekVar = !adres.startsWith(paketKok);
    final (yol, ad) = i < 0 ? (null, null) : paketYolu(adres.substring(i + 15));
    if (_acik.remove(yol) case final m?) {
      final v = (_acik[yol!] = m)[ad];
      return v == null ? (404, null) : (200, v);
    }
    if (yol != null && DateTime.now().isAfter(_paketBekle)) {
      final (durum, b) = await _dosya('$paketKok/$yol');
      // Paket yoksa içindeki dosya da yoktur.
      if (durum == 404 && (ad != null || !yedekVar)) return (404, null);
      if (b != null) {
        if (ad == null) return (200, b);
        try {
          final v = (_acik[yol] ??= _paketAc(b))[ad];
          if (_acik.length > 48) _acik.remove(_acik.keys.first);
          return v == null ? (404, null) : (200, v);
        } on Object catch (e) {
          Gunluk.yaz('HARITA paketi bozuk: $yol $e');
        }
      } else if (durum != 404) {
        _paketBekle = DateTime.now().add(const Duration(minutes: 1));
      }
    }
    return yedekVar ? _dosya(adres) : (0, null);
  }

  /// [yol] paketindeki [ad] dosyası; [ad] yoksa [yol] dosyasının kendisi. 404: veri yayında ama burada kayıt yok. 0: ulaşılamadı.
  Future<(int, Uint8List?)> al(String yol, [String? ad]) async {
    final acik = _acik.remove(yol);
    if (acik != null) {
      final v = (_acik[yol] = acik)[ad];
      return v == null ? (404, null) : (200, v);
    }
    final (durum, b) = await _dosya('$paketKok/$yol');
    if (b == null || ad == null) return (durum, b);
    try {
      final v = (_acik[yol] = _paketAc(b))[ad];
      if (_acik.length > 24) _acik.remove(_acik.keys.first);
      return v == null ? (404, null) : (200, v);
    } on Object catch (e) {
      Gunluk.yaz('VERİ paketi bozuk: $yol $e');
      return (0, null);
    }
  }

  Map<String, dynamic>? _bolum;

  /// 404 gerçekten "burada kayıt yok" mu? Bölüm sunucuda hiç yoksa (yayın eksikse) değildir.
  Future<bool> _yokGercek(String adres) async {
    if (!dogrula) return true;
    try {
      if (_bolum == null) {
        final (_, b) = await _ag('$paketKok/bilgi.json');
        if (b == null) return false;
        _bolum = (jsonDecode(utf8.decode(b)) as Map<String, dynamic>)['bolum'] as Map<String, dynamic>;
      }
      return ((_bolum![adres.substring(paketKok.length + 1).split('/').first] as num?) ?? 0) > 0;
    } catch (_) {
      return false;
    }
  }

  DateTime _paketBekle = DateTime(2000);
  final _acik = <String, Map<String, Uint8List>>{};

  /// Dosyanın paketi ve paketteki adı; tek başına duranın adı null.
  static (String?, String?) paketYolu(String yol) {
    final p = yol.split('/');
    (String, String) grup(String bas, int n, String y, String x) {
      final r = int.parse(y), c = int.parse(x.split('.').first);
      return ('$bas/${(r / n).floor()}/${(c / n).floor()}.p', '$r/$c');
    }

    return switch (p) {
      ['k', final y, final x] => grup('k', 4, y, x),
      ['p', 'b', final y, final x] => grup('b', 2, y, x),
      ['p', 't', final y, final x] => grup('t', 4, y, x),
      ['p', 'n', final y, final x] => grup('n', 8, y, x),
      ['p', 'c', final k, final y, final x] => grup('c/$k', 2, y, x),
      ['p', final k && ('0' || '1' || '2'), final y, final x] => grup(k, 2, y, x),
      ['p', ...] => (yol.substring(2), null),
      _ => (null, null),
    };
  }

  /// 'CP1', dosya sayısı (2), her dosya için ad boyu (1), ad, boy (4); sonra içerikler sırayla.
  static Map<String, Uint8List> _paketAc(Uint8List b) {
    if (b.length < 5 || b[0] != 67 || b[1] != 80 || b[2] != 49) throw const FormatException('paket değil');
    final d = ByteData.sublistView(b), l = <(String, int)>[];
    var i = 5;
    for (var n = d.getUint16(3, Endian.little); n > 0; n--) {
      final u = b[i];
      l.add((String.fromCharCodes(b, i + 1, i + 1 + u), d.getUint32(i + 1 + u, Endian.little)));
      i += 5 + u;
    }
    final out = <String, Uint8List>{};
    for (final (ad, boy) in l) {
      out[ad] = Uint8List.sublistView(b, i, i += boy);
    }
    if (i != b.length) throw const FormatException('paket eksik');
    return out;
  }

  /// Aynı dosya aynı anda iki kez istenmez.
  Future<(int, Uint8List?)> _dosya(String adres) =>
      _suren[adres] ??= _bul(adres).whenComplete(() {
        _suren.remove(adres);
      });

  Future<(int, Uint8List?)> _bul(String adres) async {
    final d = await _ac();
    final f = d == null ? null : File('${d.path}/${_ad(adres)}');
    Uint8List? eski;
    if (f != null) {
      try {
        final b = await f.readAsBytes();
        if (DateTime.now().difference(await f.lastModified()) < omur) return _cevap(b);
        eski = b;
      } on FileSystemException {
        // Daha önce inmemiş.
      }
    }
    var (durum, b) = await _ag(adres);
    if (durum == 404 && !await _yokGercek(adres)) {
      Gunluk.yaz('VERİ yayında değil: $adres');
      durum = 0;
    }
    if (durum != 200 && durum != 404) return eski == null ? (durum, null) : _cevap(eski);
    if (f != null) unawaited(_yaz(f, b ?? Uint8List(0), eski?.length ?? 0));
    return (durum, b);
  }

  /// Sunucuda olmayan dosya boş olarak saklanır.
  static (int, Uint8List?) _cevap(Uint8List b) => b.isEmpty ? (404, null) : (200, b);

  Future<(int, Uint8List?)> _ag(String adres) async {
    final sw = Stopwatch()..start();
    try {
      final i = _istemci ??= HttpClient()
        ..connectionTimeout = const Duration(seconds: 8)
        ..idleTimeout = const Duration(seconds: 20);
      final istek = await i.getUrl(Uri.parse(adres)).timeout(const Duration(seconds: 15));
      final yanit = await istek.close().timeout(const Duration(seconds: 15));
      Gunluk.ag('GET', adres, sw, durum: yanit.statusCode);
      final b = BytesBuilder(copy: false);
      await yanit.forEach(b.add).timeout(const Duration(seconds: 20));
      if (yanit.statusCode != 200) return (yanit.statusCode, null);
      final v = b.takeBytes();
      // Yarım ya da boş gelen dosya "yok" sanılıp saklanmasın; ulaşılamamış sayılır.
      if (v.isEmpty || !_saglam(adres, v)) {
        Gunluk.yaz('HARITA eksik geldi: $adres ${v.length}');
        return (0, null);
      }
      return (200, v);
    } catch (e) {
      Gunluk.ag('GET', adres, sw, hata: e);
      return (0, null);
    }
  }

  /// Paketse içi tam mı.
  static bool _saglam(String adres, Uint8List v) {
    if (!adres.endsWith('.p')) return true;
    try {
      _paketAc(v);
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> _yaz(File f, Uint8List b, int eski) async {
    try {
      // Yarım kalan yazma bozuk dosya bırakmasın.
      final g = await File('${f.path}.yeni').writeAsBytes(b);
      await g.rename(f.path);
      _dolu += b.length - eski;
      if (_dolu > sinir) await _yerAc(f.parent);
    } on FileSystemException {
      // Yer yok: saklanmaz.
    }
  }

  /// Dolu yeri sayar, sınır aşıldıysa en eskileri siler. Binlerce dosya olabilir: ayrı iş parçacığında.
  Future<void> _yerAc(Directory d) async {
    if (_siliyor) return;
    _siliyor = true;
    try {
      _dolu = await _say(d.path, sinir);
    } catch (_) {
      // Sonraki yazmada yeniden denenir.
    } finally {
      _siliyor = false;
    }
  }

  static Future<int> _say(String yol, int sinir) => Isolate.run(() {
        final l = <(DateTime, int, File)>[];
        for (final f in Directory(yol).listSync()) {
          if (f is! File) continue;
          final s = f.statSync();
          if (s.type == FileSystemEntityType.file) l.add((s.modified, s.size, f));
        }
        var dolu = l.fold(0, (t, x) => t + x.$2);
        if (dolu <= sinir) return dolu;
        l.sort((a, b) => a.$1.compareTo(b.$1));
        for (final (_, boy, f) in l) {
          if (dolu <= sinir * 0.8) break;
          f.deleteSync();
          dolu -= boy;
        }
        return dolu;
      });
}
