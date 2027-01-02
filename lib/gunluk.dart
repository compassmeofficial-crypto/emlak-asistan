import 'dart:collection';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common/sqflite_logger.dart';
import 'package:sqflite_common/sqlite_api.dart';

import 'acilis_saati.dart' if (dart.library.ffi) 'acilis_saati_ffi.dart';
import 'l10n.dart';
import 'main.dart' show kSurum, kSurumNo;
import 'theme.dart';
import 'widgets.dart';

/// Uygulama açıldığından beri olanların kaydı (yalnızca bellekte, telefondan dışarı çıkmaz).
/// Profil'de sürüm yazısına 7 kez dokununca açılan gizli ekranda görünür ve kopyalanır.
class Gunluk {
  static const _enCok = 5000;
  static final _satirlar = ListQueue<String>();
  static DateTime _acilis = DateTime.now();

  static void yaz(String metin) {
    final t = DateTime.now();
    String iki(int n) => n.toString().padLeft(2, '0');
    _satirlar.add('${iki(t.hour)}:${iki(t.minute)}:${iki(t.second)}.${t.millisecond.toString().padLeft(3, '0')} $metin');
    while (_satirlar.length > _enCok) {
      _satirlar.removeFirst();
    }
  }

  /// Açılış zaman çizelgesi: uygulama koda girdiğinden beri geçen süreyle yazar.
  static void acilis(String ne) => yaz('AÇILIŞ +${DateTime.now().difference(_acilis).inMilliseconds} ms: $ne');

  /// Simgeye dokunuştan (Android sürecin başlamasından) Dart koduna kadar geçen süre.
  static void _surecYasi() {
    if (kIsWeb) return;
    try {
      if (!Platform.isAndroid && !Platform.isLinux) return;
      final stat = File('/proc/self/stat').readAsStringSync();
      // ')' sonrasındaki ilk alan 3. alandır; sürecin başlama zamanı 22. alan (saat tıkı, saniyede 100).
      final alanlar = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
      final baslangic = int.parse(alanlar[19]);
      double? acik;
      try {
        acik = double.parse(File('/proc/uptime').readAsStringSync().split(' ').first);
      } catch (_) {
        acik = acilistanBeriSaniye();
      }
      if (acik == null) {
        yaz('AÇILIŞ simgeden koda süre ölçülemedi');
        return;
      }
      final ms = ((acik - baslangic / 100) * 1000).round();
      yaz('AÇILIŞ simgeye dokunuştan koda kadar $ms ms geçti (Android süreci başlattı, Flutter motoru yüklendi)');
    } catch (e) {
      yaz('AÇILIŞ simgeden koda süre ölçülemedi: $e');
    }
  }

  /// Ağ isteği: yöntem, adres, süre, durum kodu ya da hata.
  static void ag(String yontem, String adres, Stopwatch sw, {int? durum, Object? hata}) {
    final ne = hata != null ? 'HATA $hata' : '$durum';
    yaz('AĞ $yontem $adres → $ne (${sw.elapsedMilliseconds} ms)');
  }

  static String _kisalt(String m, [int n = 160]) {
    final t = m.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > n ? '${t.substring(0, n)}…' : t;
  }

  /// Veritabanı fabrikasını sarar: her SQL komutu, süresi ve satır sayısı yazılır.
  /// Kişisel bilgi taşıyabileceği için komutun değerleri ve sonuçları yazılmaz.
  static DatabaseFactory vtFabrikasi(DatabaseFactory f) => SqfliteDatabaseFactoryLogger(
        f,
        options: SqfliteLoggerOptions(
          type: SqfliteDatabaseFactoryLoggerType.all,
          log: (e) {
            final ms = e.sw?.elapsedMilliseconds;
            final sure = ms == null ? '' : ' ($ms ms)';
            final hata = e.error == null ? '' : ' HATA ${e.error}';
            if (e is SqfliteLoggerSqlEvent) {
              final r = e.result;
              final adet = r is List ? ' → ${r.length} satır' : (r is int ? ' → $r' : '');
              yaz('VT ${_kisalt(e.sql)}$adet$sure$hata');
            } else if (e is SqfliteLoggerBatchEvent) {
              yaz('VT toplu işlem: ${e.operations.length} komut$sure$hata');
            } else if (e is SqfliteLoggerDatabaseOpenEvent) {
              yaz('VT açıldı$sure$hata');
            } else if (e is SqfliteLoggerDatabaseCloseEvent) {
              yaz('VT kapandı$sure$hata');
            } else if (e.error != null) {
              yaz('VT$hata');
            }
          },
        ),
      );

  /// Durumu değiştiren AppState fonksiyonunun adını yazar.
  static void cagiran(String sinif) {
    final satirlar = StackTrace.current.toString().split('\n');
    // 0: cagiran, 1: notifyListeners, 2: asıl fonksiyon.
    if (satirlar.length < 3) return;
    final m = RegExp(r'^#\d+\s+(\S+)').firstMatch(satirlar[2]);
    yaz('DURUM ${m?.group(1) ?? sinif}');
  }

  static Offset? _basilan;

  /// Dokunulan yerdeki yazıyı bulur (düğme, sekme, satır).
  static void _dokunma(PointerEvent e) {
    if (e is PointerDownEvent) {
      _basilan = e.position;
      return;
    }
    if (e is! PointerUpEvent || _basilan == null) return;
    final kaydirma = (e.position - _basilan!).distance > 18;
    _basilan = null;
    if (kaydirma) {
      yaz('KAYDIRMA');
      return;
    }
    final sonuc = HitTestResult();
    WidgetsBinding.instance.hitTestInView(sonuc, e.position, e.viewId);
    String? yazi;
    // Önce tam dokunulan yazı; yoksa dokunulan düğmenin/satırın içindeki ilk yazı.
    var bakilan = 0;
    final ekran = WidgetsBinding.instance.platformDispatcher.views.first;
    final ekranAlani = ekran.physicalSize.width * ekran.physicalSize.height / (ekran.devicePixelRatio * ekran.devicePixelRatio);
    for (final h in sonuc.path) {
      final t = h.target;
      if (t is! RenderObject) continue;
      // Harita, liste gibi büyük alanların içindeki rastgele bir yazıyı (ör. harita atfı) dokunulan şey sanma.
      if (t is RenderBox && t.hasSize && t.size.width * t.size.height > ekranAlani * 0.2) break;
      yazi = _yaziBul(t);
      if (yazi != null || ++bakilan >= 8) break;
    }
    yaz('DOKUNMA ${yazi != null ? '"${_kisalt(yazi, 60)}"' : '(${e.position.dx.round()},${e.position.dy.round()})'}');
  }

  static bool _simge(int r) => (r >= 0xE000 && r <= 0xF8FF) || r >= 0xF0000;

  static String? _yaziBul(RenderObject kok) {
    String? bulunan;
    var sayac = 0;
    void ara(RenderObject r) {
      if (bulunan != null || ++sayac > 300) return;
      if (r is RenderParagraph) {
        final m = r.text.toPlainText().trim();
        // Simge yazı tipindeki karakterleri (ikonlar) atla.
        if (m.isNotEmpty && !m.runes.every(_simge)) {
          bulunan = m;
          return;
        }
      }
      r.visitChildren(ara);
    }

    ara(kok);
    return bulunan;
  }

  static AppLifecycleListener? _yasam;

  /// Hataları ve debugPrint çıktısını yakalamaya başlar; main() içinde ilk iş çağrılır.
  static void baslat() {
    _acilis = DateTime.now();
    yaz('Uygulama açıldı · sürüm $kSurum · ${defaultTargetPlatform.name}');
    // Gölgelendiricili süzgeç yalnızca Impeller'da vardır; motor buradan anlaşılır.
    if (!kIsWeb) yaz('ÇİZİM motoru: ${ImageFilter.isShaderFilterSupported ? 'Impeller' : 'Skia'}');
    _surecYasi();
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) => acilis('ilk kare ekrana çizildi'));
    final eskiPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {
      if (m != null) yaz(m);
      eskiPrint(m, wrapWidth: wrapWidth);
    };
    final eskiHata = FlutterError.onError;
    FlutterError.onError = (d) {
      yaz('HATA ${d.exceptionAsString()}\n${d.stack ?? ''}'.trimRight());
      eskiHata?.call(d);
    };
    GestureBinding.instance.pointerRouter.addGlobalRoute(_dokunma);
    _yasam = AppLifecycleListener(onStateChange: (d) => yaz('UYGULAMA ${d.name}'));
    final eskiPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      yaz('HATA $e\n$st'.trimRight());
      return eskiPlatform?.call(e, st) ?? false;
    };
  }

  static int get sayi => _satirlar.length;

  static Future<String> metin() async {
    final cihaz = kIsWeb ? 'web' : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    final b = StringBuffer()
      ..writeln('Compass Pro günlüğü')
      ..writeln('Sürüm: ${kSurumNo.isEmpty ? '' : '$kSurumNo · '}$kSurum · Cihaz: $cihaz · Dil: ${L.kod}')
      ..writeln('Açılış: $_acilis · Şimdi: ${DateTime.now()}')
      ..writeln('---');
    for (final s in _satirlar) {
      b.writeln(s);
    }
    return b.toString();
  }
}

/// Açılan ve kapanan ekranları yazar.
class GunlukGozcu extends NavigatorObserver {
  static final _ekranAdi = RegExp(r'(Screen|Ekrani|Ekran|Sayfasi|Sayfalari|Penceresi|Paywall|Formu|Detay)$');

  static String _ad(Route<dynamic>? r) {
    if (r == null) return '-';
    if (r is PopupRoute) return 'açılır pencere (${r.runtimeType})';
    // İlk sayfa tüm sekmeleri birden içerir; içinden bir ekran adı seçmek yanıltır.
    if (r.isFirst) return 'ana ekran';
    String? bulunan;
    void ara(Element e, int derinlik) {
      if (bulunan != null || derinlik > 60) return;
      final ad = e.widget.runtimeType.toString();
      if (_ekranAdi.hasMatch(ad)) {
        bulunan = ad;
        return;
      }
      e.visitChildElements((c) => ara(c, derinlik + 1));
    }

    final c = r is ModalRoute ? r.subtreeContext : null;
    if (c is Element) ara(c, 0);
    return bulunan ?? r.settings.name ?? r.runtimeType.toString();
  }

  void _yaz(String ne, Route<dynamic>? r) {
    // Sayfa ilk karede henüz kurulmamış olabiliyor; geçiş başladıktan sonra adına bakılır.
    Future<void>.delayed(const Duration(milliseconds: 400), () => Gunluk.yaz('EKRAN $ne ${_ad(r)}'));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _yaz('açıldı', route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => Gunluk.yaz('EKRAN kapandı → ${_ad(previousRoute)}');

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _yaz('değişti', newRoute);
}

/// Windows: günlüğü pencere olarak açar (ekran görüntüsü alınabilsin diye son satırlar görünür).
Future<void> gunlukPenceresiAc(BuildContext context) async {
  final metin = await Gunluk.metin();
  if (!context.mounted) return;
  final kaydir = ScrollController();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (kaydir.hasClients) kaydir.jumpTo(kaydir.position.maxScrollExtent);
  });
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(L.t('gunluk.baslik')),
      content: SizedBox(
        width: 1000,
        height: 600,
        child: Scrollbar(
          controller: kaydir,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: kaydir,
            child: SelectableText(metin,
                style: TextStyle(fontFamily: 'Consolas', fontFamilyFallback: const ['Courier New', 'monospace'], fontSize: 12, height: 1.35, color: Renk.lacivert)),
          ),
        ),
      ),
      actions: [
        FilledButton.icon(
          key: const ValueKey('gunluk-kopyala'),
          icon: const Icon(Icons.copy, size: 18),
          label: Text(L.t('gunluk.kopyala')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: metin));
            if (c.mounted) snack(c, L.t('gunluk.kopyalandi'));
          },
        ),
        OutlinedButton.icon(
          key: const ValueKey('gunluk-kaydet'),
          icon: const Icon(Icons.save_alt, size: 18),
          label: Text(L.t('gunluk.kaydet')),
          onPressed: () async {
            final f = await gunlukDosyayaKaydet(metin);
            if (c.mounted) snack(c, L.t('gunluk.kaydedildi', {'dosya': f.path}));
          },
        ),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(L.t('veri.kapat'))),
      ],
    ),
  );
  kaydir.dispose();
}

/// Windows: günlüğü masaüstüne .txt olarak yazar ve dosyayı Gezgin'de seçili gösterir
/// (WhatsApp'a belge olarak sürüklenebilsin; kopyala-yapıştır çok uzun metinde çalışmıyor).
Future<File> gunlukDosyayaKaydet(String metin, {Directory? klasor}) async {
  klasor ??= await _masaustu();
  final z = DateTime.now();
  String iki(int n) => n.toString().padLeft(2, '0');
  final f = File('${klasor.path}${Platform.pathSeparator}CompassPro-gunluk-${z.year}${iki(z.month)}${iki(z.day)}-${iki(z.hour)}${iki(z.minute)}.txt');
  await f.writeAsString(metin, flush: true);
  if (Platform.isWindows) {
    try {
      await Process.start('explorer.exe', ['/select,', f.path]);
    } catch (_) {}
  } else if (Platform.isMacOS) {
    try {
      await Process.start('open', ['-R', f.path]); // Finder'da seçili gösterir
    } catch (_) {}
  }
  return f;
}

Future<Directory> _masaustu() async {
  if (Platform.isWindows) {
    try {
      final r = await Process.run('powershell', ['-NoProfile', '-Command', "[Environment]::GetFolderPath('Desktop')"]);
      final yol = '${r.stdout}'.trim();
      if (yol.isNotEmpty && await Directory(yol).exists()) return Directory(yol);
    } catch (_) {}
    final ev = Platform.environment['USERPROFILE'];
    if (ev != null && await Directory('$ev\\Desktop').exists()) return Directory('$ev\\Desktop');
  }
  if (Platform.isMacOS) {
    final d = Directory('${Platform.environment['HOME']}/Desktop');
    if (await d.exists()) return d;
  }
  return Directory.systemTemp;
}

class GunlukEkrani extends StatefulWidget {
  const GunlukEkrani({super.key});

  @override
  State<GunlukEkrani> createState() => _GunlukEkraniState();
}

class _GunlukEkraniState extends State<GunlukEkrani> {
  late Future<String> _metin = Gunluk.metin();

  Future<void> _kopyala() async {
    final m = await Gunluk.metin();
    await Clipboard.setData(ClipboardData(text: m));
    if (mounted) snack(context, L.t('gunluk.kopyalandi'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L.t('gunluk.baslik')),
        actions: [
          IconButton(
            tooltip: L.t('gunluk.yenile'),
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _metin = Gunluk.metin()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('gunluk-kopyala'),
        onPressed: _kopyala,
        icon: const Icon(Icons.copy),
        label: Text(L.t('gunluk.kopyala')),
      ),
      body: FutureBuilder<String>(
        future: _metin,
        builder: (_, s) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          child: SelectableText(
            s.data ?? '',
            style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.35, color: Renk.lacivert),
          ),
        ),
      ),
    );
  }
}
