import 'package:flutter/material.dart';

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
class Filigran extends StatelessWidget {
  const Filigran({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: Renk.zemin,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LayoutBuilder(builder: (context, c) {
                  // Hem genişliğe hem yüksekliğe göre sınırla: yatay tutulan telefonda da sığsın.
                  final double boy = (c.maxWidth * 0.72).clamp(0.0, c.maxHeight * 0.46).toDouble();
                  return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        key: const ValueKey('filigran'),
                        opacity: kFiligranOpaklik,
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
                          valueListenable: _bosMetinler,
                          builder: (context, l, _) => AnimatedOpacity(
                            key: const ValueKey('bos-metin'),
                            opacity: l.isEmpty ? 0 : 1,
                            duration: const Duration(milliseconds: 250),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                l.isEmpty ? '' : l.last,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Renk.soluk, fontSize: 15, height: 1.3),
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
            data: tema.copyWith(scaffoldBackgroundColor: Colors.transparent),
            child: child,
          ),
        ),
      ],
    );
  }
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

  void _kaydet(String? yeni) {
    final eski = _kayitli;
    if (eski == yeni) return;
    _kayitli = yeni;
    // Build sırasında dinleyicileri tetiklememek için kare sonrasına ertele.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final l = List<String>.of(_bosMetinler.value);
      if (eski != null) l.remove(eski);
      if (yeni != null) l.add(yeni);
      _bosMetinler.value = l;
    });
  }

  bool _gorunur(BuildContext c) => TickerMode.of(c) && SekmeGorunurlugu.of(c);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
