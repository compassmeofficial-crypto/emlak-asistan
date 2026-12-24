import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

import '../../app_state.dart';
import '../../ilan_ayikla.dart';
import '../../l10n.dart';
import '../../models.dart';
import '../../widgets.dart';
import '../ortak.dart';

/// Program içi tarayıcının tek örneği: asistan açık sayfayı okuyabilsin diye kabuktan bağımsız durur.
class Tarayici extends ChangeNotifier {
  Tarayici._();
  static final ornek = Tarayici._();

  WebviewController? _c;
  String adres = '';
  String baslik = '';
  bool geri = false, ileri = false, yukleniyor = false;
  String hata = '';
  final _abonelikler = <StreamSubscription<Object?>>[];

  /// İndirme bitince kabuk "programa kaydet" sorar.
  final indirilen = ValueNotifier<String?>(null);

  WebviewController? get denetci => _c;
  bool get acik => _c?.value.isInitialized ?? false;

  Future<void> ac(Uri u) async {
    adres = u.toString();
    notifyListeners();
    final c = await _hazirla();
    if (c != null) await c.loadUrl(adres);
  }

  Future<WebviewController?> _hazirla() async {
    if (_c != null) return _c;
    final c = WebviewController();
    try {
      await c.initialize();
    } catch (e) {
      hata = '$e';
      notifyListeners();
      return null;
    }
    _abonelikler.addAll([
      c.url.listen((u) {
        adres = u;
        notifyListeners();
      }),
      c.title.listen((t) {
        baslik = t;
        notifyListeners();
      }),
      c.loadingState.listen((s) {
        yukleniyor = s == LoadingState.loading;
        notifyListeners();
      }),
      c.historyChanged.listen((h) {
        geri = h.canGoBack;
        ileri = h.canGoForward;
        notifyListeners();
      }),
      c.onDownloadEvent.listen((e) {
        if (e.kind == WebviewDownloadEventKind.downloadCompleted && e.resultFilePath.isNotEmpty) {
          indirilen.value = e.resultFilePath;
        }
      }),
    ]);
    _c = c;
    hata = '';
    notifyListeners();
    return c;
  }

  /// Açık sayfanın görünen yazısı; sayfa yoksa null.
  Future<String?> metin() async {
    final c = _c;
    if (c == null || !acik || adres.isEmpty) return null;
    try {
      final r = await c.executeScript('document.body ? document.body.innerText : ""');
      return '${r ?? ''}'.trim();
    } catch (_) {
      return null;
    }
  }

  Future<void> kapat() async {
    for (final a in _abonelikler) {
      await a.cancel();
    }
    _abonelikler.clear();
    final c = _c;
    _c = null;
    adres = '';
    baslik = '';
    notifyListeners();
    await c?.dispose();
  }
}

/// Sayfadaki ilan yazısından doldurulmuş, henüz kaydedilmemiş mülk (bulunamayan alanlar boş).
Mulk? ilandanMulk(String metin) {
  final b = IlanAyikla.coz(metin);
  // Başlık her yazıdan çıkar; fiyat ya da m² yoksa sayfa bir ilan değildir.
  if (b.fiyat == null && b.m2 == null) return null;
  return Mulk(
    baslik: b.baslik ?? '',
    tur: b.tur ?? 'daire',
    islem: b.islem ?? 'satilik',
    il: b.il ?? '',
    ilce: b.ilce ?? '',
    mahalle: b.mahalle ?? '',
    ada: b.ada ?? '',
    parsel: b.parsel ?? '',
    m2: b.m2 ?? 0,
    oda: b.oda ?? 0,
    kat: b.kat ?? 1,
    toplamKat: b.toplamKat,
    binaYasi: b.binaYasi ?? 0,
    asansor: b.asansor ?? false,
    otopark: b.otopark ?? false,
    fiyat: b.fiyat ?? 0,
  );
}

/// İndirilen belgeyi "Belgelerim/Compass Pro/<hedef>" klasörüne kopyalar.
Future<File> belgeyiKaydet(String kaynak, String hedefKlasor) async {
  final belgeler = await getApplicationDocumentsDirectory();
  String temiz(String s) => s.replaceAll(RegExp(r'[<>:"/\\|?*]'), ' ').trim();
  final d = Directory(p.join(belgeler.path, 'Compass Pro', L.t('asistan.belgeler_klasoru'), temiz(hedefKlasor)));
  await d.create(recursive: true);
  var hedef = File(p.join(d.path, p.basename(kaynak)));
  var i = 1;
  while (await hedef.exists()) {
    hedef = File(p.join(d.path, '${p.basenameWithoutExtension(kaynak)} ($i)${p.extension(kaynak)}'));
    i++;
  }
  return File(kaynak).copy(hedef.path);
}

/// Tarayıcı sayfası: kabuğun içerik alanında açılır, asistan paneli yanında kalır.
class TarayiciSayfasi extends StatefulWidget {
  const TarayiciSayfasi({super.key, required this.onKapat, required this.ilaniEkle});
  final VoidCallback onKapat;
  final VoidCallback ilaniEkle;

  @override
  State<TarayiciSayfasi> createState() => _TarayiciSayfasiState();
}

class _TarayiciSayfasiState extends State<TarayiciSayfasi> {
  final _adres = TextEditingController();
  final t = Tarayici.ornek;

  @override
  void initState() {
    super.initState();
    t.addListener(_degisti);
    t.indirilen.addListener(_indirildi);
    _adres.text = t.adres;
  }

  @override
  void dispose() {
    t.removeListener(_degisti);
    t.indirilen.removeListener(_indirildi);
    _adres.dispose();
    super.dispose();
  }

  void _degisti() {
    if (!mounted) return;
    if (_adres.text != t.adres) _adres.text = t.adres;
    setState(() {});
  }

  void _git(String s) {
    s = s.trim();
    if (s.isEmpty) return;
    final u =
        s.contains('.') && !s.contains(' ')
            ? Uri.tryParse(s.contains('://') ? s : 'https://$s')
            : Uri.https('duckduckgo.com', '/', {'q': s});
    if (u != null && (u.scheme == 'https' || u.scheme == 'http')) t.ac(u);
  }

  Future<void> _indirildi() async {
    final yol = t.indirilen.value;
    if (yol == null || !mounted) return;
    t.indirilen.value = null;
    final s = context.read<AppState>();
    final secenekler = <(String, String)>[
      ('genel', L.t('asistan.belge_genel')),
      for (final k in s.musteriler.take(40)) ('m${k.id}', '${L.t('asistan.belge_musteri')}: ${k.ad}'),
      for (final m in s.mulkler.where((m) => !m.kapandi).take(40))
        ('p${m.id}', '${L.t('asistan.belge_mulk')}: ${m.baslik.isEmpty ? m.konum : m.baslik}'),
    ];
    final secim = await showDialog<String>(
      context: context,
      builder:
          (ctx) => SimpleDialog(
            title: Text(L.t('asistan.belge_nereye', {'ad': p.basename(yol)})),
            children: [
              SizedBox(
                width: 460,
                height: 360,
                child: ListView(
                  children: [
                    for (final (id, ad) in secenekler)
                      ListTile(dense: true, title: Text(ad), onTap: () => Navigator.pop(ctx, id)),
                  ],
                ),
              ),
            ],
          ),
    );
    if (secim == null || !mounted) return;
    final klasor = secenekler.firstWhere((e) => e.$1 == secim).$2.split(': ').last;
    try {
      final f = await belgeyiKaydet(yol, secim == 'genel' ? L.t('asistan.belge_genel') : klasor);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L.t('asistan.belge_kaydedildi')),
          action: SnackBarAction(
            label: L.t('asistan.klasoru_ac'),
            onPressed: () => launchUrl(Uri.file(f.parent.path)),
          ),
        ),
      );
    } catch (e) {
      if (mounted) snack(context, L.t('asistan.belge_kaydedilemedi'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = t.denetci;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: L.t('asistan.geri'),
              onPressed: t.geri ? () => c?.goBack() : null,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            IconButton(
              tooltip: L.t('asistan.ileri'),
              onPressed: t.ileri ? () => c?.goForward() : null,
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
            IconButton(
              tooltip: L.t('asistan.yenile'),
              onPressed: c == null ? null : () => c.reload(),
              icon: const Icon(Icons.refresh_rounded),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _adres,
                onSubmitted: _git,
                style: const TextStyle(color: MR.yazi, fontSize: 13.5),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: L.t('asistan.adres_ipucu'),
                  prefixIcon: Icon(t.yukleniyor ? Icons.hourglass_top_rounded : Icons.public_rounded, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 10),
            CizgiDugme(L.t('asistan.portfoye_ekle'), ikon: Icons.add_home_work_outlined, yukseklik: 38,
                onTap: c == null ? null : widget.ilaniEkle),
            const SizedBox(width: 6),
            IconButton(
              tooltip: L.t('asistan.tarayiciyi_kapat'),
              onPressed: widget.onKapat,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child:
                t.hata.isNotEmpty
                    ? Center(child: SolukYazi(L.t('asistan.tarayici_acilamadi'), boyut: 13))
                    : (c != null && t.acik)
                    ? Webview(c)
                    : const Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
    );
  }
}
