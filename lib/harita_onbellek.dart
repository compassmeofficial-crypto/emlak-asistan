import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'gunluk.dart';

/// İnen harita dosyalarını telefonda saklar: aynı yer ikinci kez internet beklemez. Bağlantı da açık tutulur.
class HaritaOnbellek {
  HaritaOnbellek({this.klasor, this.sinir = 100 * 1024 * 1024, this.omur = const Duration(days: 30)});
  static final genel = HaritaOnbellek();

  /// Yalnızca testte verilir.
  final Directory? klasor;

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
          final d = klasor ?? Directory('${(await getApplicationCacheDirectory().timeout(const Duration(seconds: 2))).path}/harita');
          await d.create(recursive: true);
          unawaited(_yerAc(d));
          return d;
        } catch (_) {
          return null;
        }
      }();

  static String _ad(String adres) => adres.substring(adres.indexOf('/tr/') + 4).replaceAll('/', '_');

  /// (HTTP durumu, içerik); ulaşılamazsa durum 0. Aynı dosya aynı anda iki kez istenmez.
  Future<(int, Uint8List?)> indir(String adres) =>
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
    final (durum, b) = await _ag(adres);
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
      return (yanit.statusCode, yanit.statusCode == 200 ? b.takeBytes() : null);
    } catch (e) {
      Gunluk.ag('GET', adres, sw, hata: e);
      return (0, null);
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
