import 'l10n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'kitap_cevirici.dart';
import 'theme.dart';

/// Rehberli turun işaret ettiği öğelerin anahtarları. İlgili ekranlar bunları öğelerine takar.
final GlobalKey turKartAnahtari = GlobalKey(debugLabel: 'tur-kart');
final GlobalKey turProfilAnahtari = GlobalKey(debugLabel: 'tur-profil');
final GlobalKey turOzetAnahtari = GlobalKey(debugLabel: 'tur-ozet');

/// Profil ekranındaki "Turu yeniden göster" düğmesi bunu artırır, ana kabuk dinler.
final ValueNotifier<int> turIstegi = ValueNotifier<int>(0);

/// Ayarlarda turun görüldüğünü tutan anahtar.
const kTurGorulduAnahtari = 'tur_goruldu';

/// Tur katmanı ile hedef arasındaki dönüşüm: hedefin, katmanın koordinatındaki dikdörtgeni.
typedef HedefBulucu = Rect? Function(RenderBox katman);

/// Bir anahtarın taşıdığı öğenin dikdörtgenini [katman] koordinatında verir; yoksa null.
Rect? anahtardanRect(GlobalKey k, RenderBox katman) {
  final ro = k.currentContext?.findRenderObject();
  if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
  final ust = katman.globalToLocal(ro.localToGlobal(Offset.zero));
  return ust & ro.size;
}

class TurAdimi {
  const TurAdimi({
    required this.baslik,
    required this.aciklama,
    this.simge,
    this.renk = const Color(0xFFE9B94E),
    this.renk2 = const Color(0xFFFFD98A),
    this.hedef,
    this.kaydir,
    this.sekme,
    this.maddeler = const [],
  });

  final String baslik;
  final String aciklama;

  /// Kartta açıklamanın altında simgeli kısa özellik satırları.
  final List<(IconData, String)> maddeler;

  /// Null ise logo gösterilir (karşılama ve bitiş adımları).
  final IconData? simge;
  final Color renk;
  final Color renk2;

  /// Null ise adım ekranın ortasında, hedefsiz gösterilir.
  final HedefBulucu? hedef;

  /// Hedef bir liste içindeyse, adıma gelince görünür hale getirilir.
  final GlobalKey? kaydir;

  /// Bu adımda açık olması gereken sekme (alt menü sırası).
  final int? sekme;
}

/// Ekranı karartıp tek bir öğeyi çerçeveleyen, yanında açıklama kartı gösteren rehber katmanı.
/// Alt widget'ların tıklamasını yutar; yalnızca kendi düğmeleri çalışır.
class TurKatmani extends StatefulWidget {
  const TurKatmani({
    super.key,
    required this.adimlar,
    required this.onBitir,
    this.onAdim,
    this.baslangic = 0,
  });

  final List<TurAdimi> adimlar;

  /// Tur bitince ya da "Geç" ile kapatılınca çağrılır.
  final VoidCallback onBitir;

  /// Her adım gösterilmeden önce çağrılır (sekme değiştirmek için).
  final void Function(int index, TurAdimi adim)? onAdim;
  final int baslangic;

  @override
  State<TurKatmani> createState() => _TurKatmaniState();
}

class _TurKatmaniState extends State<TurKatmani> {
  late int _i = widget.baslangic;
  Rect? _rect;

  TurAdimi get _adim => widget.adimlar[_i];

  @override
  void initState() {
    super.initState();
    _adimaGec(_i, ilk: true);
  }

  void _adimaGec(int yeni, {bool ilk = false}) {
    if (!ilk) setState(() => _i = yeni);
    widget.onAdim?.call(_i, _adim);
    final k = _adim.kaydir?.currentContext;
    // Liste içindeki hedefi görünür yap, sonra çerçeveyi yeniden hesapla.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _adim.kaydir?.currentContext ?? k;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.3, duration: const Duration(milliseconds: 250));
      }
    });
  }

  void _hesapla() {
    if (!mounted) return;
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize) return;
    final yeni = _adim.hedef?.call(ro);
    if (yeni != _rect) setState(() => _rect = yeni);
  }

  @override
  Widget build(BuildContext context) {
    // Hedefin yeri ancak yerleşimden sonra bilinir; değişirse bir kez daha çiz.
    WidgetsBinding.instance.addPostFrameCallback((_) => _hesapla());
    final son = _i == widget.adimlar.length - 1;
    return LayoutBuilder(builder: (context, c) {
      final boy = c.biggest;
      // Android'in alt gezinme çubuğu ve üstteki durum çubuğu: kart bunların altına girmesin.
      final pay = MediaQuery.viewPaddingOf(context);
      final ust = pay.top, alt = pay.bottom;
      // Hedefin yalnızca ekranda görünen kısmı hesaba katılır; ekran dışındaysa kart ekranın altına konur.
      final gorunur = Rect.fromLTRB(0, ust, boy.width, boy.height - alt);
      final hamRect = _rect?.inflate(6);
      final rect = hamRect == null || !hamRect.overlaps(gorunur) ? null : hamRect.intersect(gorunur);
      final hedefDisarida = hamRect != null && rect == null;
      final kartGenislik = math.min(boy.width - 32, 380.0);
      // Kart hedefin üstünde ya da altında, hangisinde daha çok yer varsa orada durur.
      final ustAlan = rect == null ? 0.0 : rect.top - ust - 14 - 24;
      final altAlan = rect == null ? 0.0 : boy.height - alt - rect.bottom - 14 - 24;
      final altta = rect != null && ustAlan > altAlan;
      // Hedef çok büyükse ya da ekranın dışına taşıyorsa kart ekranın altına, hedefin üstüne konur.
      final sigmiyor = hedefDisarida || (rect != null && math.max(ustAlan, altAlan) < 220);
      void sonraki() => son ? widget.onBitir() : _adimaGec(_i + 1);
      // Kartın boş yerine dokunmak da ileri götürür; kart üstündeki düğmeler kendi işini yapar.
      // Kart, hedefin üstünde ya da altında kalan alana sığsın; sığmazsa açıklaması kayar.
      // Kart hiçbir zaman ekranın yarısından fazlasını kaplamaz; arkadaki ekran görünür kalır.
      final gorunen = boy.height - ust - alt;
      final kartAlani = math.min(
          gorunen * 0.5,
          rect == null && !sigmiyor
              ? gorunen - 48
              : (sigmiyor ? gorunen * 0.5 : math.max(ustAlan, altAlan)));
      final kart = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: sonraki,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: kartAlani),
          child: _TurKarti(
          adim: _adim,
          index: _i,
          toplam: widget.adimlar.length,
          son: son,
          onGec: widget.onBitir,
          onOnceki: _i > 0 ? () => _adimaGec(_i - 1) : null,
          onSonraki: sonraki,
        ),
        ),
      );
      return Stack(
        key: const ValueKey('tur-katmani'),
        children: [
          // Alttaki ekrana dokunmayı engelleyen, hedef çerçevesi olan perde; ekranın her yerine dokunmak ileri götürür.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: sonraki,
              child: TweenAnimationBuilder<Rect?>(
                // Tween'in hedefi null olamaz; hedefsiz adımda boş dikdörtgene
                // gidilir ve delik hiç çizilmez.
                tween: RectTween(end: rect ?? Rect.zero),
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                builder: (context, r, _) =>
                    CustomPaint(painter: _PerdePainter(rect == null ? null : r)),
              ),
            ),
          ),
          if (rect == null && !sigmiyor)
            Padding(
              padding: EdgeInsets.only(top: ust, bottom: alt),
              child: Center(child: SizedBox(width: kartGenislik, child: kart)),
            )
          else if (sigmiyor)
            Positioned(
              left: (boy.width - kartGenislik) / 2,
              width: kartGenislik,
              bottom: 24 + alt,
              child: kart,
            )
          else if (altta)
            Positioned(
              left: (boy.width - kartGenislik) / 2,
              width: kartGenislik,
              bottom: boy.height - rect!.top + 14,
              child: kart,
            )
          else
            Positioned(
              left: (boy.width - kartGenislik) / 2,
              width: kartGenislik,
              top: rect!.bottom + 14,
              child: kart,
            ),
        ],
      );
    });
  }
}

class _PerdePainter extends CustomPainter {
  _PerdePainter(this.delik);
  final Rect? delik;

  @override
  void paint(Canvas canvas, Size size) {
    final tam = Offset.zero & size;
    final perde = Paint()..color = const Color(0xFF0B1F3A).withValues(alpha: 0.82);
    if (delik == null || delik!.width < 2) {
      canvas.drawRect(tam, perde);
      return;
    }
    final rr = RRect.fromRectAndRadius(delik!, const Radius.circular(16));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(tam)
        ..addRRect(rr),
      perde,
    );
    canvas.drawRRect(
      rr.inflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xFFE9B94E).withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xFFE9B94E),
    );
  }

  @override
  bool shouldRepaint(_PerdePainter old) => old.delik != delik;
}

class _TurKarti extends StatelessWidget {
  const _TurKarti({
    required this.adim,
    required this.index,
    required this.toplam,
    required this.son,
    required this.onGec,
    required this.onOnceki,
    required this.onSonraki,
  });

  final TurAdimi adim;
  final int index, toplam;
  final bool son;
  final VoidCallback onGec;
  final VoidCallback? onOnceki;
  final VoidCallback onSonraki;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Renk.yuzey, // koyu temada da yazılarla aynı temadan gelsin (beyaz kartta açık yazı okunmuyordu)
      elevation: 12,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _TurSimgesi(adim: adim),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    adim.baslik,
                    key: const ValueKey('tur-baslik'),
                    style: TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      color: Renk.lacivert,
                    ),
                  ),
                ),
                // "Geç" başlığın yanında: uzun dillerde alttaki düğmelerle yan yana sığmıyordu.
                if (!son)
                  TextButton(
                    key: const ValueKey('tur-gec'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 36),
                      foregroundColor: Renk.soluk,
                    ),
                    onPressed: onGec,
                    child: Text(L.t('tur.gec')),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adim.aciklama,
                      style: TextStyle(fontSize: 14.5, height: 1.4, color: Renk.soluk),
                    ),
                    if (adim.maddeler.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (simge, metin) in adim.maddeler)
                            Container(
                              padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
                              decoration: BoxDecoration(
                                color: adim.renk.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(simge, size: 15, color: adim.renk),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(metin,
                                      style: TextStyle(
                                          fontSize: 12.5, fontWeight: FontWeight.w600, color: Renk.lacivert)),
                                ),
                              ]),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var k = 0; k < toplam; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: k == index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: k == index ? const Color(0xFFE9B94E) : Renk.cizgi,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onOnceki != null)
                  OutlinedButton(
                    key: const ValueKey('tur-onceki'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: onOnceki,
                    child: Text(L.t('tur.onceki')),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('tur-sonraki'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: onSonraki,
                  child: Text(son ? L.t('tur.bitir') : L.t('tur.sonraki')),
                ),
              ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TurSimgesi extends StatelessWidget {
  const _TurSimgesi({required this.adim});
  final TurAdimi adim;

  @override
  Widget build(BuildContext context) {
    if (adim.simge == null) {
      return SizedBox(
        width: 44,
        height: 44,
        child: Image.asset('assets/logo/amblem_ikon.png', fit: BoxFit.contain),
      );
    }
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [adim.renk, adim.renk2],
        ),
      ),
      child: Icon(adim.simge, color: Colors.white, size: 24),
    );
  }
}

/// Karşılama sayfalarının sonucu.
enum KarsilamaSonucu { turuBaslat, atla }

/// Tam ekran, kaydırılabilir 3 sayfalık karşılama. İlk açılışta tur öncesi gösterilir.
class KarsilamaSayfalari extends StatefulWidget {
  const KarsilamaSayfalari({super.key});

  @override
  State<KarsilamaSayfalari> createState() => _KarsilamaSayfalariState();
}

class _Sayfa {
  const _Sayfa(this.baslik, this.metin, this.simgeler, this.renk, this.renk2, [this.maddeler = const []]);
  final String baslik, metin;
  final List<IconData> simgeler; // [0] büyük, diğerleri etrafında küçük
  final Color renk, renk2;

  /// Sayfanın altında özellik çipleri (simge, kısa ad).
  final List<(IconData, String)> maddeler;
}

List<_Sayfa> get _sayfalar => [
  _Sayfa(
    L.t('tur.compass_pro_ya_hos_geldin'),
    L.t('tur.emlakcilar_icin_degerleme_musteri_'),
    [],
    Color(0xFFE9B94E),
    Color(0xFFFFD98A),
  ),
  _Sayfa(
    L.t('tur.mulk_ve_musterini_yonet'),
    L.t('k11.mulk_metin'),
    [Icons.apartment_rounded, Icons.groups_rounded, Icons.handshake_outlined],
    Color(0xFF0FA38A),
    Color(0xFF3CD3B0),
    [
      (Icons.apartment_rounded, L.t('f.portfoy')),
      (Icons.person_search_rounded, L.t('f.talep')),
      (Icons.join_inner_rounded, L.t('f.eslesme')),
      (Icons.description_outlined, L.t('f.soz')),
      (Icons.thumb_up_alt_outlined, L.t('f.geri')),
      (Icons.table_view_outlined, L.t('aktar.buton')),
    ],
  ),
  _Sayfa(
    L.t('tur.degerle_planla_sun'),
    L.t('k11.sun_metin'),
    [Icons.calculate_rounded, Icons.map_outlined, Icons.event_available_rounded],
    Color(0xFF2F7BEA),
    Color(0xFF5AA7FF),
    [
      (Icons.analytics_outlined, L.t('f.degerleme')),
      (Icons.radar_rounded, L.t('cevre.baslik')),
      (Icons.verified_user_outlined, L.t('deprem.baslik')),
      (Icons.picture_as_pdf_outlined, L.t('f.pdf')),
      (Icons.route_rounded, L.t('f.rota')),
      (Icons.summarize_outlined, L.t('rapor.buton')),
    ],
  ),
  _Sayfa(
    L.t('tur.akilli_baslik'),
    L.t('k11.akilli_metin'),
    [Icons.notifications_active_rounded, Icons.phone_callback_rounded, Icons.auto_awesome_rounded],
    Color(0xFF8E5CE0),
    Color(0xFFB892FF),
    [
      (Icons.alarm_rounded, L.t('f.yetki')),
      (Icons.trending_down_rounded, L.t('f.fiyat')),
      (Icons.phone_callback_outlined, L.t('f.arama')),
      (Icons.payments_outlined, L.t('f.tahsil')),
      (Icons.qr_code_2_rounded, L.t('tabela.buton')),
      (Icons.auto_awesome_outlined, L.t('paylasim.gorsel')),
    ],
  ),
  _Sayfa(
    L.t('k11.piyasa_baslik'),
    L.t('k11.piyasa_metin'),
    [Icons.show_chart_rounded, Icons.currency_exchange_rounded, Icons.location_city_rounded],
    Color(0xFFE8604C),
    Color(0xFFFF9A6B),
    [
      (Icons.currency_exchange_rounded, L.t('f.kur')),
      (Icons.trending_up_rounded, L.t('piyasa.kira_baslik')),
      (Icons.location_city_rounded, L.t('donusum.baslik')),
      (Icons.account_balance_outlined, L.t('f.faiz')),
      (Icons.payments_rounded, L.t('gelir.baslik')),
    ],
  ),
  _Sayfa(
    L.t('kars.yabanci_baslik'),
    L.t('kars.yabanci_metin'),
    [Icons.public_rounded, Icons.translate_rounded, Icons.currency_exchange_rounded],
    Color(0xFFE0457B),
    Color(0xFFFF7FA8),
    [
      (Icons.translate_rounded, L.t('f.dil')),
      (Icons.attach_money_rounded, L.t('f.doviz')),
      (Icons.flag_outlined, L.t('f.vatandas')),
      (Icons.chat_outlined, L.t('f.wa')),
    ],
  ),
];

class _KarsilamaSayfalariState extends State<KarsilamaSayfalari> {
  int _sayfa = 0;

  void _git(int i) => setState(() => _sayfa = i);

  @override
  Widget build(BuildContext context) {
    final son = _sayfa == _sayfalar.length - 1;
    void ileri() => son ? Navigator.pop(context, KarsilamaSonucu.turuBaslat) : _git(_sayfa + 1);
    return Scaffold(
      // Ekranın her yerine dokunmak ileri götürür (Geç ve Geri düğmeleri kendi işini yapar).
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: ileri,
        child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0B1F3A), Color(0xFF14336A)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey('karsilama-gec'),
                  onPressed: () => Navigator.pop(context, KarsilamaSonucu.atla),
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: Text(L.t('tur.gec')),
                ),
              ),
              Expanded(
                child: KitapCevirici(
                  index: _sayfa,
                  onChanged: _git,
                  children: [
                    for (var i = 0; i < _sayfalar.length; i++)
                      _KitapYapragi(child: _SayfaGorunumu(sayfa: _sayfalar[i], ilk: i == 0)),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var k = 0; k < _sayfalar.length; k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: k == _sayfa ? 22 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: k == _sayfa ? const Color(0xFFE9B94E) : Colors.white24,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_sayfa > 0)
                      OutlinedButton(
                        key: const ValueKey('karsilama-geri'),
                        onPressed: () => _git(_sayfa - 1),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                        ),
                        child: Text(L.t('tur.geri')),
                      ),
                    if (_sayfa == 0) const Spacer(),
                    const SizedBox(width: 12),
                    // Uzun dillerde ("Rozpocznij przewodnik") taşmasın: kalan yere sığar, gerekirse iki satır olur.
                    Flexible(
                      child: FilledButton(
                      key: const ValueKey('karsilama-sonraki'),
                      onPressed: ileri,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE9B94E),
                        foregroundColor: const Color(0xFF0B1F3A),
                        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                      ),
                      child: Text(son ? L.t('tur.turu_baslat') : L.t('tur.sonraki'), textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _SayfaGorunumu extends StatelessWidget {
  const _SayfaGorunumu({required this.sayfa, required this.ilk});
  final _Sayfa sayfa;
  final bool ilk;

  @override
  Widget build(BuildContext context) {
    // Küçük ekranda ya da uzun çeviride taşmasın: simge alanı yüksekliğe göre küçülür,
    // yine sığmazsa tüm içerik orantılı ölçeklenir.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: LayoutBuilder(builder: (context, c) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: c.maxWidth,
            child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: (c.maxHeight * (sayfa.maddeler.isEmpty ? 0.42 : 0.26)).clamp(90.0, 220.0),
            child: ilk
                ? Image.asset('assets/logo/amblem_ikon.png', fit: BoxFit.contain)
                : _SimgeKumesi(sayfa: sayfa),
          ),
          const SizedBox(height: 28),
          Text(
            sayfa.baslik,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: Yazi.serif,
              fontWeight: FontWeight.w700,
              fontSize: 26,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            sayfa.metin,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, height: 1.45, color: Colors.white70),
          ),
          if (sayfa.maddeler.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (simge, ad) in sayfa.maddeler)
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: sayfa.renk.withValues(alpha: 0.18),
                      border: Border.all(color: sayfa.renk2.withValues(alpha: 0.7)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(simge, size: 16, color: sayfa.renk2),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(ad,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
              ],
            ),
          ],
        ],
            ),
          ),
        ),
      )),
    );
  }
}

class _SimgeKumesi extends StatelessWidget {
  const _SimgeKumesi({required this.sayfa});
  final _Sayfa sayfa;

  @override
  Widget build(BuildContext context) {
    Widget kutu(IconData i, double boy, Alignment hiza, double acik) => Align(
          alignment: hiza,
          child: Container(
            width: boy,
            height: boy,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(boy * 0.3),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(sayfa.renk, Colors.white, acik)!,
                  Color.lerp(sayfa.renk2, Colors.white, acik)!,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: sayfa.renk.withValues(alpha: 0.45),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Icon(i, color: Colors.white, size: boy * 0.5),
          ),
        );
    return Stack(
      children: [
        kutu(sayfa.simgeler[0], 128, Alignment.center, 0),
        kutu(sayfa.simgeler[1], 70, const Alignment(-0.78, -0.55), 0.12),
        kutu(sayfa.simgeler[2], 70, const Alignment(0.78, 0.6), 0.12),
      ],
    );
  }
}

/// Karşılama sayfası: çevrilirken arkasını göstermesin diye opak, kenarı altın çizgili bir yaprak.
class _KitapYapragi extends StatelessWidget {
  const _KitapYapragi({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x55E9B94E)),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF16356B), Color(0xFF0E2650)],
          ),
        ),
        child: child,
      ),
    );
  }
}
