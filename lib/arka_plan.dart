import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

import 'filigran.dart';
import 'l10n.dart';
import 'theme.dart';
import 'ui.dart';
import 'widgets.dart';

/// Ana sekmelerin zemini: klasik logo filigranı ya da beş tasarımdan biri.
enum ArkaPlanSecimi {
  klasik,
  pusula,
  bodrum,
  zeka,
  desen,
  dunya;

  /// Uygulama içinde kullanılan, yazı okunsun diye soluklaştırılmış logosuz görsel.
  String zemin({required bool koyu}) => 'assets/arka/${name}_${koyu ? 'koyu' : 'acik'}.webp';

  /// Telefona indirilen tam boy, logolu görsel.
  String get indirilen => 'assets/arka/$name.jpg';
}

/// Seçimi tutar, telefona kaydeder ve dinleyenleri uyarır.
class ArkaPlan extends ChangeNotifier {
  ArkaPlan._();

  static final ArkaPlan ornek = ArkaPlan._();

  ArkaPlanSecimi _secim = ArkaPlanSecimi.klasik;
  static ArkaPlanSecimi get secim => ornek._secim;

  static Future<File?> _dosya() async {
    if (kIsWeb) return null;
    try {
      final d = await getApplicationSupportDirectory();
      return File('${d.path}${Platform.pathSeparator}arka_plan.txt');
    } catch (_) {
      return null;
    }
  }

  static Future<void> baslat() async {
    try {
      final f = await _dosya();
      if (f != null && await f.exists()) {
        final ad = (await f.readAsString()).trim();
        ornek._secim =
            ArkaPlanSecimi.values.firstWhere((e) => e.name == ad, orElse: () => ArkaPlanSecimi.klasik);
      }
    } catch (_) {}
    Renk.desenli = secim != ArkaPlanSecimi.klasik;
  }

  static Future<void> sec(ArkaPlanSecimi yeni) async {
    if (yeni == ornek._secim) return;
    ornek._secim = yeni;
    Renk.desenli = yeni != ArkaPlanSecimi.klasik;
    ornek.notifyListeners();
    try {
      final f = await _dosya();
      if (f != null) await f.writeAsString(yeni.name);
    } catch (_) {}
  }

  /// Görseli telefonun galerisine ("Compass Pro" albümü) koyar.
  static Future<void> indir(ArkaPlanSecimi s) async {
    final veri = await rootBundle.load(s.indirilen);
    final d = await getTemporaryDirectory();
    final f = File('${d.path}${Platform.pathSeparator}compass_pro_${s.name}.jpg');
    await f.writeAsBytes(veri.buffer.asUint8List(veri.offsetInBytes, veri.lengthInBytes), flush: true);
    try {
      await Gal.putImage(f.path, album: 'Compass Pro');
    } finally {
      try {
        await f.delete();
      } catch (_) {}
    }
  }
}

/// Profil > Arka plan: zemin seçimi ve görseli telefona indirme. Sayfanın kendi zemini de seçilen
/// tasarımdır, seçim anında görülür.
class ArkaPlanEkrani extends StatefulWidget {
  const ArkaPlanEkrani({super.key});

  @override
  State<ArkaPlanEkrani> createState() => _ArkaPlanEkraniState();
}

class _ArkaPlanEkraniState extends State<ArkaPlanEkrani> {
  ArkaPlanSecimi? _inen;

  Future<void> _indir(ArkaPlanSecimi s) async {
    if (_inen != null) return;
    setState(() => _inen = s);
    var tamam = true;
    try {
      await ArkaPlan.indir(s);
    } catch (_) {
      tamam = false;
    }
    if (!mounted) return;
    setState(() => _inen = null);
    snack(context, L.t(tamam ? 'arka.indirildi' : 'arka.indirilemedi'));
  }

  @override
  Widget build(BuildContext context) {
    return Filigran(
      sayfaZemini: true,
      child: Scaffold(
        appBar: AppBar(title: Text(L.t('arka.baslik'))),
        body: ListenableBuilder(
          listenable: ArkaPlan.ornek,
          builder: (context, _) => LayoutBuilder(builder: (context, c) {
            const bosluk = 12.0;
            final sutun = (c.maxWidth / 190).floor().clamp(2, 4);
            final w = (c.maxWidth - 32 - bosluk * (sutun - 1)) / sutun;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              Kart(
                margin: const EdgeInsets.only(bottom: 14),
                child: Text(L.t('arka.aciklama'),
                    style: TextStyle(color: Renk.soluk, fontSize: 13.5, height: 1.4)),
              ),
              Wrap(
                spacing: bosluk,
                runSpacing: bosluk,
                children: [
                  for (final s in ArkaPlanSecimi.values)
                    SizedBox(
                      width: w,
                      child: _Secenek(s, iniyor: _inen == s, onIndir: _inen == null ? () => _indir(s) : null),
                    ),
                ],
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

/// Tasarım adı: uzun kelime dar karta sığmazsa bölünmek yerine küçülür.
class _Ad extends StatelessWidget {
  const _Ad(this.ad);
  final String ad;

  @override
  Widget build(BuildContext context) {
    final stil = DefaultTextStyle.of(context)
        .style
        .merge(TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Renk.lacivert));
    return LayoutBuilder(builder: (context, c) {
      final olcek = MediaQuery.textScalerOf(context);
      final tp = TextPainter(
          text: TextSpan(text: ad, style: stil), textDirection: Directionality.of(context), textScaler: olcek)
        ..layout();
      final oran = (c.maxWidth / (tp.minIntrinsicWidth + 1)).clamp(0.5, 1.0);
      tp.dispose();
      return Text(ad, style: stil.copyWith(fontSize: 14 * oran));
    });
  }
}

class _Secenek extends StatelessWidget {
  const _Secenek(this.s, {required this.iniyor, required this.onIndir});
  final ArkaPlanSecimi s;
  final bool iniyor;
  final VoidCallback? onIndir;

  @override
  Widget build(BuildContext context) {
    final secili = ArkaPlan.secim == s;
    final klasik = s == ArkaPlanSecimi.klasik;
    return Material(
      color: Renk.yuzey,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: secili ? kAltin : Renk.cizgi, width: secili ? 2.4 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          selected: secili,
          label: L.t('arka.${s.name}'),
          excludeSemantics: true,
          child: InkWell(
            key: ValueKey('arka-${s.name}'),
            onTap: () => ArkaPlan.sec(s),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AspectRatio(
                aspectRatio: 0.66,
                child: klasik
                    ? ColoredBox(
                        color: Renk.zemin,
                        child: Center(
                          child: FractionallySizedBox(
                            widthFactor: 0.6,
                            child: Opacity(
                                opacity: 0.45, child: Image.asset('assets/logo/amblem_ikon.png', cacheWidth: 400)),
                          ),
                        ),
                      )
                    : Image.asset(s.indirilen, fit: BoxFit.cover, alignment: const Alignment(0, -0.45), cacheWidth: 540),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(children: [
                  Expanded(child: _Ad(L.t('arka.${s.name}'))),
                  const SizedBox(width: 6),
                  Icon(secili ? Icons.check_circle_rounded : Icons.circle_outlined,
                      size: 21, color: secili ? Renk.altinYazi : Renk.soluk),
                ]),
              ),
            ]),
          ),
        ),
        if (!klasik)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: OutlinedButton.icon(
              key: ValueKey('arka-indir-${s.name}'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
              onPressed: onIndir,
              icon: iniyor
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_rounded, size: 18),
              label: Text(L.t('arka.indir'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5)),
            ),
          ),
      ]),
    );
  }
}
