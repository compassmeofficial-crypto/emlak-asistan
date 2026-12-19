import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'theme.dart';
import 'widgets.dart' show snack;

/// Mülk fotoğrafları cihazda, uygulamanın kendi klasöründe tutulur (buluta gitmez).
/// Veritabanında yalnızca dosya adları saklanır.
class FotoDeposu {
  /// En fazla kaç fotoğraf eklenebilir (sunum ve bellek için makul sınır).
  static const enCok = 12;

  /// Web demosunda dosya sistemi yok; fotoğraf özelliği yalnızca Android/iOS'ta çalışır.
  static bool get destekli => !kIsWeb;

  static String? _kokYol;
  static Future<Directory>? _klasor;

  static Future<Directory> klasor() => _klasor ??= () async {
        final d = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'mulk_foto'));
        if (!await d.exists()) await d.create(recursive: true);
        _kokYol = d.path;
        return d;
      }();

  /// Klasör yolu daha önce çözüldüyse senkron verir (liste kaydırılırken titremesin diye).
  static String? get kokYol => _kokYol;

  static Future<File> dosya(String ad) async => File(p.join((await klasor()).path, ad));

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
      await File(x.path).copy(p.join(klasorYolu, ad));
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
    await File(x.path).copy(p.join((await klasor()).path, ad));
    return ad;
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
        child: const Icon(Icons.image_not_supported_outlined, color: Renk.soluk),
      );

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return _yerTutucu();
    Widget resim(String kok) => Image.file(
          File(p.join(kok, ad)),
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

/// Mülk formundaki fotoğraf bölümü: küçük resimler, kaldırma ve ekleme düğmesi.
class FotoSecici extends StatefulWidget {
  const FotoSecici({super.key, required this.fotolar, required this.onEklendi, required this.onKaldirildi});
  final List<String> fotolar;
  final void Function(List<String> adlar) onEklendi;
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
            title: const Text('Galeriden seç'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Fotoğraf çek'),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (kamera == null || !mounted) return;
    setState(() => _yukleniyor = true);
    try {
      final adlar = await FotoDeposu.sec(kamera: kamera, kalan: FotoDeposu.enCok - widget.fotolar.length);
      if (adlar.isNotEmpty) widget.onEklendi(adlar);
    } catch (e) {
      if (mounted) snack(context, 'Fotoğraf eklenemedi: $e');
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text('Fotoğraf eklemek için uygulamayı telefonda açın (web demosunda kapalı).',
            style: TextStyle(color: Renk.soluk, fontSize: 12)),
      );
    }
    final doldu = widget.fotolar.length >= FotoDeposu.enCok;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Fotoğraflar', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(width: 8),
          Text('${widget.fotolar.length}/${FotoDeposu.enCok}',
              style: const TextStyle(color: Renk.soluk, fontSize: 12)),
        ]),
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
                    key: const ValueKey('foto-ekle'),
                    width: 92,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: Renk.lacivertAcik,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Renk.lacivert.withValues(alpha: 0.25)),
                    ),
                    child: _yukleniyor
                        ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                        : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.add_a_photo_outlined, color: Renk.lacivert),
                            SizedBox(height: 4),
                            Text('Ekle', style: TextStyle(color: Renk.lacivert, fontWeight: FontWeight.w700, fontSize: 12)),
                          ]),
                  ),
                ),
              for (final ad in widget.fotolar)
                Container(
                  key: ValueKey('foto-$ad'),
                  width: 92,
                  margin: const EdgeInsets.only(right: 8),
                  child: Stack(fit: StackFit.expand, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: MulkFoto(ad, onizleme: true),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => widget.onKaldirildi(ad),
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

/// Mülk detayındaki fotoğraf galerisi: kaydırılır, dokununca tam ekran açılır.
class FotoGaleri extends StatefulWidget {
  const FotoGaleri({super.key, required this.fotolar});
  final List<String> fotolar;

  @override
  State<FotoGaleri> createState() => _FotoGaleriState();
}

class _FotoGaleriState extends State<FotoGaleri> {
  final _c = PageController();
  int _i = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tamEkran(int baslangic) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _TamEkranFoto(fotolar: widget.fotolar, baslangic: baslangic)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fotolar;
    if (f.isEmpty || !FotoDeposu.destekli) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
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
            if (f.length > 1)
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

/// Mülk formundaki video bölümü: en fazla bir video, süre sınırı yok.
class VideoSecici extends StatefulWidget {
  const VideoSecici({super.key, required this.video, required this.onEklendi, required this.onKaldirildi});
  final String video;
  final void Function(String ad) onEklendi;
  final void Function(String ad) onKaldirildi;

  @override
  State<VideoSecici> createState() => _VideoSeciciState();
}

class _VideoSeciciState extends State<VideoSecici> {
  bool _yukleniyor = false;
  int _boyut = 0;

  @override
  void initState() {
    super.initState();
    _boyutuOku();
  }

  @override
  void didUpdateWidget(covariant VideoSecici old) {
    super.didUpdateWidget(old);
    if (old.video != widget.video) _boyutuOku();
  }

  Future<void> _boyutuOku() async {
    if (widget.video.isEmpty || !FotoDeposu.destekli) return;
    final b = await FotoDeposu.boyut(widget.video);
    if (mounted) setState(() => _boyut = b);
  }

  Future<void> _ekle() async {
    final kamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.video_library_outlined),
            title: const Text('Galeriden video seç'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: const Text('Video çek'),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (kamera == null || !mounted) return;
    setState(() => _yukleniyor = true);
    try {
      final ad = await FotoDeposu.videoSec(kamera: kamera);
      if (ad != null) widget.onEklendi(ad);
    } catch (e) {
      if (mounted) snack(context, 'Video eklenemedi: $e');
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FotoDeposu.destekli) return const SizedBox.shrink();
    final videoVar = widget.video.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Video', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 8),
        if (videoVar)
          Container(
            key: const ValueKey('video-secili'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Renk.lacivert,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              const Icon(Icons.play_circle_fill, color: Colors.white, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Video eklendi',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  if (_boyut > 0)
                    Text(_boyutMetni(_boyut), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ),
              IconButton(
                tooltip: 'Videoyu kaldır',
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => widget.onKaldirildi(widget.video),
              ),
            ]),
          )
        else
          GestureDetector(
            onTap: _yukleniyor ? null : _ekle,
            child: Container(
              key: const ValueKey('video-ekle'),
              height: 56,
              decoration: BoxDecoration(
                color: Renk.lacivertAcik,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Renk.lacivert.withValues(alpha: 0.25)),
              ),
              child: _yukleniyor
                  ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                  : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.video_call_outlined, color: Renk.lacivert),
                      SizedBox(width: 8),
                      Text('Video ekle',
                          style: TextStyle(color: Renk.lacivert, fontWeight: FontWeight.w700)),
                    ]),
            ),
          ),
        const SizedBox(height: 4),
        const Text('Süre sınırı yok. Uzun videolar telefonda yer kaplar.',
            style: TextStyle(color: Renk.soluk, fontSize: 11)),
      ]),
    );
  }
}

/// Mülk detayındaki video oynatıcı.
class MulkVideo extends StatefulWidget {
  const MulkVideo(this.ad, {super.key, this.tamEkran = false});
  final String ad;
  final bool tamEkran;

  @override
  State<MulkVideo> createState() => _MulkVideoState();
}

class _MulkVideoState extends State<MulkVideo> {
  VideoPlayerController? _c;
  bool _hata = false;

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    try {
      final f = await FotoDeposu.dosya(widget.ad);
      if (!await f.exists()) throw const FileSystemException('Video dosyası bulunamadı');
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
    } catch (_) {
      if (mounted) setState(() => _hata = true);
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
      govde = const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: Text('Video açılamadı.', style: TextStyle(color: Colors.white70))),
      );
    } else if (c == null) {
      govde = const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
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
        VideoProgressIndicator(c, allowScrubbing: true, padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            colors: const VideoProgressColors(playedColor: Color(0xFFE9B94E), bufferedColor: Colors.white24, backgroundColor: Colors.white12)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 4, 6),
          child: Row(children: [
            IconButton(
              tooltip: oynuyor ? 'Duraklat' : 'Oynat',
              icon: Icon(oynuyor ? Icons.pause : Icons.play_arrow, color: Colors.white),
              onPressed: () => oynuyor ? c.pause() : c.play(),
            ),
            Text('${_sure(c.value.position)} / ${_sure(c.value.duration)}',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const Spacer(),
            if (!widget.tamEkran)
              IconButton(
                tooltip: 'Tam ekran',
                icon: const Icon(Icons.fullscreen, color: Colors.white),
                onPressed: () {
                  c.pause();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        backgroundColor: Colors.black,
                        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                        body: Center(child: MulkVideo(widget.ad, tamEkran: true)),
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
      margin: widget.tamEkran ? EdgeInsets.zero : const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(widget.tamEkran ? 0 : 20),
      ),
      clipBehavior: Clip.antiAlias,
      child: govde,
    );
  }
}
