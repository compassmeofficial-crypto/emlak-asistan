import 'l10n.dart';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'gunluk.dart';
import 'models.dart' show MedyaKaydi, medyaTurleri;
import 'theme.dart';
import 'yedek.dart' show yedekBoyutMetni;
import 'widgets.dart' show snack;

/// Mülk fotoğrafları cihazda, uygulamanın kendi klasöründe tutulur (buluta gitmez).
/// Veritabanında yalnızca dosya adları saklanır.
class FotoDeposu {
  /// En fazla kaç fotoğraf eklenebilir (sunum ve bellek için makul sınır).
  static const enCok = 50;

  /// Mülk başına en fazla video (iç ve dış mekan toplamı).
  static const enCokVideo = 5;

  /// Web demosunda dosya sistemi yok; fotoğraf özelliği yalnızca Android/iOS'ta çalışır.
  static bool get destekli => !kIsWeb;

  static String? _kokYol;
  static Future<Directory>? _klasor;

  /// Windows'ta dosyalar Belgeler'de değil AppData'dadır (veritabanının yanında). Windows'un
  /// "Denetimli klasör erişimi" gibi korumaları Belgeler'e yazmayı engelleyebiliyor: o zaman
  /// kayıtlar geçiyor, fotoğraflar geçmiyordu.
  @visibleForTesting
  static bool? appDataSinama;
  static bool get _appData => appDataSinama ?? (!kIsWeb && (Platform.isWindows || Platform.isMacOS));

  static Future<Directory> klasor() => _klasor ??= _klasorHazirla();

  static Future<Directory> _klasorHazirla() async {
    try {
      final belgeler = _appData ? null : await getApplicationDocumentsDirectory();
      final d = Directory(p.join((belgeler ?? await getApplicationSupportDirectory()).path, 'mulk_foto'));
      if (!await d.exists()) await d.create(recursive: true);
      // Mac'te eski sürüm yok; Belgeler'e bakmak boşuna izin sorusu çıkarır.
      if (_appData && (appDataSinama != null || !Platform.isMacOS)) {
        try {
          await eskiKlasordenAl(Directory(p.join((await getApplicationDocumentsDirectory()).path, 'mulk_foto')), d);
        } catch (e) {
          Gunluk.yaz('MEDYA eski klasör okunamadı HATA $e');
        }
      }
      _kokYol = d.path;
      return d;
    } catch (e) {
      // Hata saklanmaz: sonraki istekte yeniden denenir.
      _klasor = null;
      Gunluk.yaz('MEDYA klasörü açılamadı HATA $e');
      rethrow;
    }
  }

  /// Eski sürümlerin Belgeler'deki dosyalarını bir kez kopyalar; asılları yerinde kalır.
  /// Kopyalanamayan dosya olursa sonraki açılışta kalanlar yeniden denenir.
  @visibleForTesting
  static Future<void> eskiKlasordenAl(Directory eski, Directory yeni) async {
    final bitti = File(p.join(yeni.path, '.tasindi'));
    if (await bitti.exists()) return;
    var alinan = 0, hata = 0;
    if (await eski.exists()) {
      await for (final f in eski.list()) {
        if (f is! File) continue;
        final ad = p.basename(f.path);
        // Yarım kalmış aktarımlar alınmaz.
        if (ad.endsWith('.geliyor') || ad.endsWith('.indiriliyor')) continue;
        final hedef = File(p.join(yeni.path, ad));
        if (await hedef.exists()) continue;
        try {
          final gecici = await f.copy('${hedef.path}.geliyor');
          // Profil resminde hangi tarafın yeni olduğuna dosya tarihinden bakılabiliyor: tarih korunur.
          await gecici.setLastModified(await f.lastModified());
          await gecici.rename(hedef.path);
          alinan++;
        } catch (e) {
          hata++;
          Gunluk.yaz('MEDYA taşınamadı $ad HATA $e');
        }
      }
    }
    if (hata == 0) await bitti.writeAsString('');
    Gunluk.yaz('MEDYA eski klasörden $alinan dosya alındı, $hata hata');
  }

  /// Testler: klasör yeniden belirlensin.
  @visibleForTesting
  static void klasoruUnut() {
    _klasor = null;
    _kokYol = null;
  }

  /// Klasör yolu daha önce çözüldüyse senkron verir (liste kaydırılırken titremesin diye).
  static String? get kokYol => _kokYol;

  static Future<File> dosya(String ad) async => File(p.join((await klasor()).path, ad));

  /// Eşitlemeyle (telefon ya da ofis ağı) bir medya dosyası sonradan gelince artar.
  /// Resimler buna bakar: dosya gelmeden çizilip "bulunamadı" kalan resim yeniden çizilir.
  static final ValueNotifier<int> surum = ValueNotifier(0);
  static bool _yenilemeBekliyor = false;

  /// Arka planda bir medya dosyası yazıldı. Ardı ardına gelen dosyalar tek yenilemede toplanır.
  static void geldi() {
    if (_yenilemeBekliyor) return;
    _yenilemeBekliyor = true;
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      _yenilemeBekliyor = false;
      // Dosya yokken denenip başarısız olan resimler önbellekte kalmasın.
      try {
        PaintingBinding.instance.imageCache
          ..clear()
          ..clearLiveImages();
      } catch (_) {}
      surum.value++;
    });
  }

  /// Galeriden (birden çok) ya da kameradan seçer, uygulama klasörüne kopyalar, dosya adlarını döner.
  /// İptal edilirse boş liste döner.
  static Future<List<String>> sec({required bool kamera, required int kalan}) async {
    if (kalan <= 0) return const [];
    final picker = ImagePicker();
    final List<XFile> secilen;
    if (kamera) {
      final x = await picker.pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 82);
      secilen = x == null ? const [] : [x];
    } else if (kalan == 1) {
      final x = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
      secilen = x == null ? const [] : [x];
    } else {
      secilen = await picker.pickMultiImage(maxWidth: 1600, imageQuality: 82, limit: kalan);
    }
    final klasorYolu = (await klasor()).path;
    final adlar = <String>[];
    var sayac = 0;
    for (final x in secilen.take(kalan)) {
      var uzanti = p.extension(x.path).toLowerCase();
      if (uzanti.isEmpty || uzanti.length > 5) uzanti = '.jpg';
      final ad = '${DateTime.now().microsecondsSinceEpoch}_${sayac++}$uzanti';
      final hedef = p.join(klasorYolu, ad);
      await File(x.path).copy(hedef);
      if (kamera) await _galeriyeKaydet(hedef, video: false);
      adlar.add(ad);
    }
    return adlar;
  }

  /// Galeriden ya da kameradan tek video seçer ve kopyalar. Süre sınırı konmaz.
  /// İptal edilirse null döner.
  static Future<String?> videoSec({required bool kamera}) async {
    final x = await ImagePicker().pickVideo(source: kamera ? ImageSource.camera : ImageSource.gallery);
    if (x == null) return null;
    var uzanti = p.extension(x.path).toLowerCase();
    if (uzanti.isEmpty || uzanti.length > 5) uzanti = '.mp4';
    final ad = 'video_${DateTime.now().microsecondsSinceEpoch}$uzanti';
    final hedef = p.join((await klasor()).path, ad);
    await File(x.path).copy(hedef);
    if (kamera) await _galeriyeKaydet(hedef, video: true);
    return ad;
  }

  /// Kamerayla çekilen fotoğraf/video telefonun galerisinde de görünsün (Compass Pro albümü).
  /// Başarısız olursa kayıt akışı bozulmaz; dosya yine uygulama klasöründe durur.
  static Future<void> _galeriyeKaydet(String yol, {required bool video}) async {
    try {
      if (video) {
        await Gal.putVideo(yol, album: 'Compass Pro');
      } else {
        await Gal.putImage(yol, album: 'Compass Pro');
      }
    } catch (_) {}
  }

  /// Dosya boyutu (bayt); dosya yoksa 0.
  static Future<int> boyut(String ad) async {
    try {
      final f = await dosya(ad);
      return await f.exists() ? await f.length() : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> sil(String ad) async {
    try {
      final f = await dosya(ad);
      if (await f.exists()) await f.delete();
    } catch (_) {
      // Dosya zaten yoksa ya da silinemiyorsa kayıt akışı bozulmasın.
    }
  }

  static Future<void> silHepsini(Iterable<String> adlar) async {
    for (final a in adlar) {
      await sil(a);
    }
  }
}

/// Tek bir mülk fotoğrafı. Dosya bulunamazsa soluk bir yer tutucu gösterir.
class MulkFoto extends StatelessWidget {
  const MulkFoto(this.ad, {super.key, this.fit = BoxFit.cover, this.genislik, this.yukseklik, this.onizleme = false});
  final String ad;
  final BoxFit fit;
  final double? genislik, yukseklik;

  /// true ise küçük gösterim için bellekte küçültülmüş çözülür.
  final bool onizleme;

  Widget _yerTutucu() => Container(
        width: genislik,
        height: yukseklik,
        color: Renk.notrAcik,
        alignment: Alignment.center,
        child: Icon(Icons.image_not_supported_outlined, color: Renk.soluk),
      );

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return _yerTutucu();
    // Dosya eşitlemeyle sonradan gelirse resim kendiliğinden yenilenir.
    return ValueListenableBuilder<int>(
      valueListenable: FotoDeposu.surum,
      builder: (context, surum, _) => _ciz(surum),
    );
  }

  Widget _ciz(int surum) {
    Widget resim(String kok) => Image.file(
          File(p.join(kok, ad)),
          key: ValueKey('$ad#$surum'),
          width: genislik,
          height: yukseklik,
          fit: fit,
          cacheWidth: onizleme ? 360 : null,
          errorBuilder: (_, __, ___) => _yerTutucu(),
        );
    final kok = FotoDeposu.kokYol;
    if (kok != null) return resim(kok);
    return FutureBuilder<Directory>(
      future: FotoDeposu.klasor(),
      builder: (_, s) => s.hasData ? resim(s.data!.path) : _yerTutucu(),
    );
  }
}

/// Fotoğraf ve video bölümlerinin üstündeki başlık: toplam sayı ve üst sınır.
class MedyaBaslik extends StatelessWidget {
  const MedyaBaslik(this.baslik, this.toplam, this.enCok, {super.key});
  final String baslik;
  final int toplam;
  final int enCok;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(baslik, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Renk.lacivert)),
          const SizedBox(width: 10),
          Text('$toplam / $enCok',
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: toplam >= enCok ? Renk.kirmizi : Renk.soluk)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(L.t('foto.en_fazla_zorunlu_degil'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Renk.soluk, fontSize: 11)),
          ),
        ]),
      );
}

/// Mülk formundaki fotoğraf bölümü (genel, iç mekan ya da dış mekan): küçük resimler,
/// kaldırma ve ekleme düğmesi. Üç bölümün toplamı en fazla [FotoDeposu.enCok] fotoğraf olabilir.
class FotoSecici extends StatefulWidget {
  const FotoSecici({
    super.key,
    required this.tur,
    required this.fotolar,
    required this.onEklendi,
    required this.onKaldirildi,
  });
  final String tur; // 'genel' | 'ic' | 'dis'
  final List<MedyaKaydi> fotolar; // üç bölümün hepsi
  final void Function(List<String> adlar, String tur) onEklendi;
  final void Function(String ad) onKaldirildi;

  @override
  State<FotoSecici> createState() => _FotoSeciciState();
}

class _FotoSeciciState extends State<FotoSecici> {
  bool _yukleniyor = false;

  Future<void> _ekle() async {
    final kamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(L.t('foto.galeriden_sec')),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(L.t('foto.fotograf_cek')),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (kamera == null || !mounted) return;
    setState(() => _yukleniyor = true);
    try {
      final adlar = await FotoDeposu.sec(kamera: kamera, kalan: FotoDeposu.enCok - widget.fotolar.length);
      if (adlar.isNotEmpty) widget.onEklendi(adlar, widget.tur);
    } catch (e) {
      if (mounted) snack(context, L.t('foto.eklenemedi', {'hata': e}));
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return const SizedBox.shrink();
    final buradakiler = [for (final f in widget.fotolar) if (f.tur == widget.tur) f];
    final doldu = widget.fotolar.length >= FotoDeposu.enCok;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(L.t('foto.fotograflar_baslik', {'tur': medyaTurleri[widget.tur]}),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 8),
        SizedBox(
          height: 92,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (!doldu)
                GestureDetector(
                  onTap: _yukleniyor ? null : _ekle,
                  child: Container(
                    key: ValueKey('foto-ekle-${widget.tur}'),
                    width: 92,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: Renk.lacivertAcik,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Renk.lacivert.withValues(alpha: 0.25)),
                    ),
                    child: _yukleniyor
                        ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                        : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.add_a_photo_outlined, color: Renk.lacivert),
                            SizedBox(height: 4),
                            Text(L.t('foto.ekle'), style: TextStyle(color: Renk.lacivert, fontWeight: FontWeight.w700, fontSize: 12)),
                          ]),
                  ),
                ),
              for (final f in buradakiler)
                Container(
                  key: ValueKey('foto-${f.ad}'),
                  width: 92,
                  margin: const EdgeInsets.only(right: 8),
                  child: Stack(fit: StackFit.expand, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: MulkFoto(f.ad, onizleme: true),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => widget.onKaldirildi(f.ad),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close, size: 15, color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Mülk detayındaki fotoğraf galerisi: kategoriye göre süzülür, kaydırılır, dokununca tam ekran açılır.
class FotoGaleri extends StatefulWidget {
  const FotoGaleri({super.key, required this.fotolar});
  final List<MedyaKaydi> fotolar;

  @override
  State<FotoGaleri> createState() => _FotoGaleriState();
}

class _FotoGaleriState extends State<FotoGaleri> {
  PageController _c = PageController();
  int _i = 0;
  String? _filtre; // null = tümü

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  List<String> get _adlar => [
        for (final f in widget.fotolar)
          if (_filtre == null || f.tur == _filtre) f.ad,
      ];

  void _filtreSec(String? t) {
    _c.dispose();
    setState(() {
      _filtre = t;
      _i = 0;
      _c = PageController();
    });
  }

  void _tamEkran(int baslangic) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _TamEkranFoto(fotolar: _adlar, baslangic: baslangic)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fotolar.isEmpty || !FotoDeposu.destekli) return const SizedBox.shrink();
    final f = _adlar;
    final turler = [for (final t in medyaTurleri.keys) if (widget.fotolar.any((x) => x.tur == t)) t];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (turler.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final t in <String?>[null, ...turler])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      label: Text(t == null
                          ? L.t('foto.tumu_n', {'n': widget.fotolar.length})
                          : '${medyaTurleri[t]} (${widget.fotolar.where((x) => x.tur == t).length})'),
                      selected: _filtre == t,
                      onSelected: (_) => _filtreSec(t),
                    ),
                  ),
              ]),
            ),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(children: [
              PageView.builder(
                controller: _c,
                itemCount: f.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => _tamEkran(i),
                  child: SizedBox.expand(child: MulkFoto(f[i])),
                ),
              ),
              if (f.length > 1 && f.length <= 12)
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var k = 0; k < f.length; k++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: k == _i ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: k == _i ? Colors.white : Colors.white54,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ]),
                ),
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                  child: Text('${_i + 1}/${f.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _TamEkranFoto extends StatelessWidget {
  const _TamEkranFoto({required this.fotolar, required this.baslangic});
  final List<String> fotolar;
  final int baslangic;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: PageView.builder(
        controller: PageController(initialPage: baslangic),
        itemCount: fotolar.length,
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(child: MulkFoto(fotolar[i], fit: BoxFit.contain)),
        ),
      ),
    );
  }
}

String _boyutMetni(int bayt) {
  if (bayt <= 0) return '';
  final mb = bayt / (1024 * 1024);
  return mb >= 1024 ? '${(mb / 1024).toStringAsFixed(1)} GB' : '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
}

/// Mülk formundaki video bölümü (genel, iç mekan ya da dış mekan). Süre sınırı yok;
/// üç bölümün toplamı en fazla [FotoDeposu.enCokVideo] video olabilir.
class VideoSecici extends StatefulWidget {
  const VideoSecici({
    super.key,
    required this.tur,
    required this.videolar,
    required this.onEklendi,
    required this.onKaldirildi,
  });
  final String tur; // 'genel' | 'ic' | 'dis'
  final List<MedyaKaydi> videolar; // üç bölümün hepsi
  final void Function(String ad, String tur) onEklendi;
  final void Function(String ad) onKaldirildi;

  @override
  State<VideoSecici> createState() => _VideoSeciciState();
}

class _VideoSeciciState extends State<VideoSecici> {
  bool _yukleniyor = false;

  Future<void> _ekle() async {
    final kamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.video_library_outlined),
            title: Text(L.t('foto.galeriden_video_sec')),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: Text(L.t('foto.video_cek')),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (kamera == null || !mounted) return;
    setState(() => _yukleniyor = true);
    try {
      final ad = await FotoDeposu.videoSec(kamera: kamera);
      if (ad != null) widget.onEklendi(ad, widget.tur);
    } catch (e) {
      if (mounted) snack(context, L.t('foto.video_eklenemedi', {'hata': e}));
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return const SizedBox.shrink();
    final buradakiler = [for (final v in widget.videolar) if (v.tur == widget.tur) v];
    final doldu = widget.videolar.length >= FotoDeposu.enCokVideo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(L.t('foto.videolar_baslik', {'tur': medyaTurleri[widget.tur]}),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 8),
        for (final v in buradakiler)
          Container(
            key: ValueKey('video-${v.ad}'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(color: Renk.lacivertDolgu, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.play_circle_fill, color: Colors.white, size: 30),
              const SizedBox(width: 12),
              Expanded(child: _VideoBilgisi(v.ad)),
              IconButton(
                tooltip: L.t('foto.videoyu_kaldir'),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => widget.onKaldirildi(v.ad),
              ),
            ]),
          ),
        if (!doldu)
          GestureDetector(
            onTap: _yukleniyor ? null : _ekle,
            child: Container(
              key: ValueKey('video-ekle-${widget.tur}'),
              height: 52,
              decoration: BoxDecoration(
                color: Renk.lacivertAcik,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Renk.lacivert.withValues(alpha: 0.25)),
              ),
              child: _yukleniyor
                  ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                  : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.video_call_outlined, color: Renk.lacivert),
                      SizedBox(width: 8),
                      Text(L.t('foto.video_ekle'), style: TextStyle(color: Renk.lacivert, fontWeight: FontWeight.w700)),
                    ]),
            ),
          )
        else if (buradakiler.isEmpty)
          Text(L.t('foto.video_sinirina_ulasildi_yer_acmak'),
              style: TextStyle(color: Renk.soluk, fontSize: 12)),
      ]),
    );
  }
}

class _VideoBilgisi extends StatelessWidget {
  const _VideoBilgisi(this.ad);
  final String ad;

  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
        future: FotoDeposu.boyut(ad),
        builder: (_, s) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(L.t('foto.video_eklendi'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          if ((s.data ?? 0) > 0)
            Text(_boyutMetni(s.data!), style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );
}

/// Detaydaki video bölümü: genel, iç mekan ve dış mekan başlıkları altında, dokununca açılan oynatıcılar.
/// Yalnızca bir video varsa o da kendi (çoğunlukla "Genel") başlığı altında listelenir.
class VideoBolumu extends StatelessWidget {
  const VideoBolumu({super.key, required this.videolar});
  final List<MedyaKaydi> videolar;

  @override
  Widget build(BuildContext context) {
    if (videolar.isEmpty || !FotoDeposu.destekli) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final t in medyaTurleri.keys)
        if (videolar.any((v) => v.tur == t)) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(L.t('foto.videolar_baslik', {'tur': medyaTurleri[t]}),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          ),
          for (final e in videolar.where((v) => v.tur == t).toList().asMap().entries)
            MulkVideo(e.value.ad,
                key: ValueKey('oynatici-${e.value.ad}'),
                etiket: L.t('foto.video_n', {'n': e.key + 1})),
        ],
    ]);
  }
}

/// Tek video oynatıcı. Birden çok video aynı anda yüklenmesin diye dosya yalnızca
/// "oynat"a basılınca açılır.
class MulkVideo extends StatefulWidget {
  const MulkVideo(this.ad,
      {super.key, this.tamEkran = false, this.otomatikBaslat = false, this.etiket});
  final String ad;

  /// Kapalıyken satırda görünen ad ("Video 1" gibi).
  final String? etiket;
  final bool tamEkran;
  final bool otomatikBaslat;

  @override
  State<MulkVideo> createState() => _MulkVideoState();
}

class _MulkVideoState extends State<MulkVideo> {
  VideoPlayerController? _c;
  bool _hata = false;
  bool _aciliyor = false;

  @override
  void initState() {
    super.initState();
    if (widget.otomatikBaslat) _baslat();
  }

  Future<void> _baslat() async {
    if (_aciliyor || _c != null) return;
    setState(() => _aciliyor = true);
    try {
      final f = await FotoDeposu.dosya(widget.ad);
      if (!await f.exists()) throw FileSystemException(L.t('foto.video_dosyasi_bulunamadi'));
      final c = VideoPlayerController.file(f);
      await c.initialize();
      c.addListener(() {
        if (mounted) setState(() {});
      });
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _c = c);
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _hata = true);
    } finally {
      if (mounted) setState(() => _aciliyor = false);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  String _sure(Duration d) {
    String iki(int n) => n.toString().padLeft(2, '0');
    final s = d.inSeconds;
    final sa = s ~/ 3600, dk = (s % 3600) ~/ 60, sn = s % 60;
    return sa > 0 ? '$sa:${iki(dk)}:${iki(sn)}' : '${iki(dk)}:${iki(sn)}';
  }

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return const SizedBox.shrink();
    final c = _c;
    Widget govde;
    if (_hata) {
      govde = AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: Text(L.t('foto.video_acilamadi'), style: TextStyle(color: Colors.white70))),
      );
    } else if (c == null && !widget.tamEkran) {
      // Kapalı hâl: dar bir satır. Fotoğraf boyunda siyah kutular sayfayı uzatıyordu.
      govde = InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _baslat,
        child: SizedBox(
          height: 56,
          child: Row(children: [
            const SizedBox(width: 14),
            _aciliyor
                ? const SizedBox(
                    width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                : const Icon(Icons.play_circle_fill, color: Colors.white, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(widget.etiket ?? L.t('foto.video'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
            FutureBuilder<int>(
              future: FotoDeposu.boyut(widget.ad),
              builder: (_, sn) => Text(
                  sn.hasData && sn.data! > 0 ? yedekBoyutMetni(sn.data!) : '',
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ),
            const SizedBox(width: 14),
          ]),
        ),
      );
    } else if (c == null) {
      govde = AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: _aciliyor
              ? const CircularProgressIndicator(color: Colors.white)
              : const Icon(Icons.play_arrow, color: Colors.white, size: 40),
        ),
      );
    } else {
      final oynuyor = c.value.isPlaying;
      govde = Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(alignment: Alignment.center, children: [
          AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
          GestureDetector(
            onTap: () => oynuyor ? c.pause() : c.play(),
            child: AnimatedOpacity(
              opacity: oynuyor ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 40),
              ),
            ),
          ),
        ]),
        VideoProgressIndicator(c,
            allowScrubbing: true,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            colors: const VideoProgressColors(
                playedColor: Color(0xFFE9B94E), bufferedColor: Colors.white24, backgroundColor: Colors.white12)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 4, 6),
          child: Row(children: [
            IconButton(
              tooltip: oynuyor ? L.t('foto.duraklat') : L.t('foto.oynat'),
              icon: Icon(oynuyor ? Icons.pause : Icons.play_arrow, color: Colors.white),
              onPressed: () => oynuyor ? c.pause() : c.play(),
            ),
            Text('${_sure(c.value.position)} / ${_sure(c.value.duration)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const Spacer(),
            if (!widget.tamEkran)
              IconButton(
                tooltip: L.t('foto.tam_ekran'),
                icon: const Icon(Icons.fullscreen, color: Colors.white),
                onPressed: () {
                  c.pause();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        backgroundColor: Colors.black,
                        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                        body: Center(child: MulkVideo(widget.ad, tamEkran: true, otomatikBaslat: true)),
                      ),
                    ),
                  );
                },
              ),
          ]),
        ),
      ]);
    }
    return Container(
      margin: widget.tamEkran ? EdgeInsets.zero : const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(widget.tamEkran ? 0 : 20),
      ),
      clipBehavior: Clip.antiAlias,
      child: govde,
    );
  }
}
