import 'package:flutter/material.dart';

import 'arka_plan.dart';
import 'theme.dart';

const _emblem = 'assets/logo/amblem_ikon.png';

/// Logonun arka plandaki görünürlüğü.
const double kFiligranOpaklik = 0.20;

/// Ekranda şu an görünen boş-ekran metinleri (en son görünen sonda). Doluysa logonun altında
/// gösterilir; veri girilip [BosEkran] kalkınca metin kaybolur, logo filigran olarak kalır.
final ValueNotifier<List<String>> _bosMetinler = ValueNotifier<List<String>>(const []);

/// Uygulama zemini: ortada, bütünüyle görünür, %20 opaklıkta logo. İçerik (kartlar, listeler) bu
/// katmanın ÜSTÜNDE durur, yani yazılar filigranın altında kalmaz. Sekme sayfalarının zemini şeffaf
/// yapılır ki logo kartların arasından görünsün; açılan alt sayfalar etkilenmez.
class Filigran extends StatefulWidget {
  const Filigran({super.key, required this.child, this.sayfaZemini = false});
  final Widget child;

  /// true: bu Filigran tek bir sayfaya aittir (kitap çevirme sırasında logo ve boş-ekran yazısı
  /// sayfayla birlikte hareket eder). Sayfa görünür olmasa bile kendi yazısını gösterir.
  final bool sayfaZemini;

  @override
  State<Filigran> createState() => _FiligranState();
}

class _FiligranState extends State<Filigran> {
  // Yalnızca sayfa zemininde kendi yazı listesi vardır; aksi halde uygulama geneli kullanılır.
  late final ValueNotifier<List<String>> _kendi = ValueNotifier<List<String>>(const []);

  ValueNotifier<List<String>> get _liste => widget.sayfaZemini ? _kendi : _bosMetinler;

  @override
  void dispose() {
    _kendi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: ArkaPlan.ornek,
      builder: (context, _) => _kur(context, tema, ArkaPlan.secim),
    );
  }

  Widget _kur(BuildContext context, ThemeData tema, ArkaPlanSecimi secim) {
    final desenli = secim != ArkaPlanSecimi.klasik;
    return _BosMetinKapsami(
      liste: _liste,
      sayfaZemini: widget.sayfaZemini,
      child: Stack(
      children: [
        if (desenli)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ColoredBox(
                  color: Renk.zemin,
                  child: Image.asset(
                    secim.zemin(koyu: Renk.koyu),
                    key: const ValueKey('arka-plan'),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: ColoredBox(
            color: desenli ? Colors.transparent : Renk.zemin,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LayoutBuilder(builder: (context, c) {
                  // Hem genişliğe hem yüksekliğe göre sınırla: yatay tutulan telefonda da sığsın.
                  final double boy = (c.maxWidth * 0.72).clamp(0.0, c.maxHeight * 0.46).toDouble();
                  return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Desenli zeminde logo çizilmez ama yeri korunur, yazı aynı yerde kalır.
                      Opacity(
                        key: const ValueKey('filigran'),
                        opacity: desenli ? 0 : kFiligranOpaklik,
                        child: SizedBox(
                          width: boy,
                          child: Image.asset(_emblem, fit: BoxFit.fitWidth),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Yüksekliği sabit: metin gelip gidince logo yerinden oynamasın.
                      SizedBox(
                        height: 88,
                        child: ValueListenableBuilder<List<String>>(
                          valueListenable: _liste,
                          builder: (context, l, _) => AnimatedOpacity(
                            key: const ValueKey('bos-metin'),
                            opacity: l.isEmpty ? 0 : 1,
                            // Sayfa zemininde yazı anında gelir; sayfa çevrilirken gecikmesin.
                            duration: widget.sayfaZemini ? Duration.zero : const Duration(milliseconds: 250),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: desenli ? Renk.yuzey.withValues(alpha: 0.88) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Padding(
                                    padding: desenli
                                        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
                                        : EdgeInsets.zero,
                                    child: Text(
                                      l.isEmpty ? '' : l.last,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Renk.soluk, fontSize: 15, height: 1.3),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  );
                }),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Theme(
            data: tema.copyWith(
              scaffoldBackgroundColor: Colors.transparent,
              // Başlık şeridi deseni kesmesin.
              appBarTheme: desenli ? tema.appBarTheme.copyWith(backgroundColor: Colors.transparent) : null,
            ),
            child: widget.child,
          ),
        ),
      ],
    ),
    );
  }
}

/// BosEkran'ın yazısını hangi Filigran'a bildireceğini söyler.
class _BosMetinKapsami extends InheritedWidget {
  const _BosMetinKapsami({required this.liste, required this.sayfaZemini, required super.child});
  final ValueNotifier<List<String>> liste;
  final bool sayfaZemini;

  static _BosMetinKapsami? of(BuildContext c) => c.getInheritedWidgetOfExactType<_BosMetinKapsami>();

  @override
  bool updateShouldNotify(_BosMetinKapsami eski) => eski.liste != liste || eski.sayfaZemini != sayfaZemini;
}

/// Sekmenin şu an seçili olup olmadığını alt widget'lara bildirir. IndexedStack görünmeyen
/// sekmelerin ticker'larını kapatmaz; bu yüzden "görünüyor mu" bilgisi buradan gelir.
class SekmeGorunurlugu extends InheritedWidget {
  const SekmeGorunurlugu({super.key, required this.aktif, required super.child});
  final bool aktif;

  /// Sekme dışında (alt sayfa, test) kullanılıyorsa görünür kabul edilir.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SekmeGorunurlugu>()?.aktif ?? true;

  @override
  bool updateShouldNotify(SekmeGorunurlugu eski) => eski.aktif != aktif;
}

/// Boş liste işareti: kendisi görünmez, ama ekranda durduğu sürece metni logonun altında gösterir.
/// Veri girilip bu widget kalkınca metin kaybolur; logo yerinde kalır.
class BosEkran extends StatefulWidget {
  const BosEkran(this.metin, {super.key});
  final String metin;

  @override
  State<BosEkran> createState() => _BosEkranState();
}

class _BosEkranState extends State<BosEkran> {
  String? _kayitli;
  ValueNotifier<List<String>>? _liste; // yazıyı kaydettiğimiz liste (dispose'ta aynısından çıkarılır)
  bool _sayfaZemini = false;

  void _kaydet(String? yeni) {
    final eski = _kayitli;
    final liste = _liste ?? _bosMetinler;
    if (eski == yeni) return;
    _kayitli = yeni;
    // Build sırasında dinleyicileri tetiklememek için kare sonrasına ertele.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final l = List<String>.of(liste.value);
      if (eski != null) l.remove(eski);
      if (yeni != null) l.add(yeni);
      // Filigran kaldırılmış olabilir (dispose edilmiş liste güncellenmez).
      try {
        liste.value = l;
      } catch (_) {}
    });
  }

  // Sayfa zemininde her sayfa kendi yazısını taşır; genel zeminde yalnızca seçili sekme sayılır.
  bool _gorunur(BuildContext c) => _sayfaZemini || (TickerMode.of(c) && SekmeGorunurlugu.of(c));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kapsam = _BosMetinKapsami.of(context);
    _liste = kapsam?.liste;
    _sayfaZemini = kapsam?.sayfaZemini ?? false;
    // Yalnızca seçili sekmedeki boş ekranlar sayılır.
    _kaydet(_gorunur(context) ? widget.metin : null);
  }

  @override
  void didUpdateWidget(BosEkran eski) {
    super.didUpdateWidget(eski);
    _kaydet(_gorunur(context) ? widget.metin : null);
  }

  @override
  void dispose() {
    _kaydet(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
