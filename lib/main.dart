import 'dart:async';
import 'package:flutter/foundation.dart';
import 'filigran.dart';
import 'gunluk.dart';
import 'kitap_cevirici.dart';
import 'bildirim.dart';
import 'kfe_yukle.dart';
import 'doviz.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'yedek.dart' show yedekHatirlatmaGerekli;
import 'yedek_uyari.dart';
import 'screens/profile_screen.dart';
import 'l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'cevre_analizi.dart';
import 'db.dart';
import 'screens/acilis_ekrani.dart';
import 'screens/customers_screen.dart';
import 'screens/portfolio_screen.dart';
import 'screens/plan_screen.dart';
import 'screens/today_screen.dart';
import 'tur.dart';
import 'tel/eslesme_baglantisi.dart';
import 'tel/eslestir_ekrani.dart';
import 'tel/silme_onayi.dart';
import 'tel/tel_istemci.dart';
import 'screens/tools_screen.dart';
import 'services/billing.dart';
import 'tema_modu.dart';
import 'theme.dart';
import 'yatay.dart';

/// Derleme numarası (APK'yı derleyen iş akışı doldurur; yerelde "yerel").
const kSurum = String.fromEnvironment('SURUM', defaultValue: 'yerel');

final _gozcu = GunlukGozcu();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Gunluk.baslat();
  EslesmeBaglantisi.ornek.baslat();
  await L.baslat();
  await TemaModu.baslat();
  await Bildirimler.baslat();
  // Açılış animasyonu veritabanı yüklenmeden başlasın: önce ekranı çiz, veriyi arkada yükle.
  runApp(const _Baslat());
}

class _Baslat extends StatefulWidget {
  const _Baslat();

  @override
  State<_Baslat> createState() => _BaslatState();
}

class _BaslatState extends State<_Baslat> {
  bool _animBitti = false;
  late final Future<(AppState, BillingService)> _hazir = _yukle();
  final _adim = ValueNotifier<String>(L.t('main.basliyor'));

  Future<T> _sureli<T>(String ad, Future<T> is_) {
    _adim.value = ad;
    Gunluk.yaz('Açılış adımı: $ad');
    return is_.catchError((Object e, StackTrace st) {
      Gunluk.yaz('HATA ($ad) $e\n$st');
      throw e;
    }).timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError(L.t('main.adim_bitmedi', {'ad': ad})));
  }

  Future<(AppState, BillingService)> _yukle() async {
    final veri = () async {
      await _sureli(L.t('main.tarih_bicimleri'), initializeDateFormatting());
      final db = await _sureli(L.t('main.veritabani_aciliyor'), Db.open());
      final state = AppState(db);
      await _sureli(L.t('main.veriler_okunuyor'), state.load());
      await CevreAnalizi.yukle();
      Gunluk.acilis('veriler okundu');
      _adim.value = L.t('main.satin_alma_servisi');
      final billing =
          BillingService(onProChanged: state.setPro, ayar: () => state.ayar, ayarYaz: state.setAyar);
      Gunluk.odemeDurumu = () => billing.tanilama;
      billing.init(); // Ürünler arka planda yüklenir.
      // Bilgisayarla eşleşme (yalnızca telefonda; eşleşme yoksa hiçbir şey yapmaz).
      if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) {
        unawaited(TelIstemci.ornek.baslat(state));
      }
      return (state, billing);
    }();
    // Animasyonun bitmesini build içinde (AcilisKapisi.onBitti) bekleriz; veri geç gelirse o beklenir.
    return veri;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(AppState, BillingService)>(
      future: _hazir,
      builder: (context, snap) {
        if (snap.hasData && _animBitti) {
          final (state, billing) = snap.data!;
          return MultiProvider(
            providers: [
              ChangeNotifierProvider<AppState>.value(value: state),
              ChangeNotifierProvider<BillingService>.value(value: billing),
              ChangeNotifierProvider<TelIstemci>.value(value: TelIstemci.ornek),
            ],
            child: EmlakApp(acilis: false, tur: state.ayar[kTurGorulduAnahtari] != '1'),
          );
        }
        if (snap.hasError) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SelectableText(L.t('main.acilamadi', {'surum': kSurum, 'hata': snap.error})),
                ),
              ),
            ),
          );
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (c, child) => TemaKoprusu(builder: (_) => ekranCercevesi(c, child)),
          theme: tasarimTemasi(),
          darkTheme: tasarimTemasi(koyu: true),
          themeMode: TemaModu.themeMode,
          locale: L.locale,
          supportedLocales: [for (final d in kDiller) Locale(d.kod)],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: AcilisKapisi(
            onBitti: () {
              if (mounted) setState(() => _animBitti = true);
            },
            child: Scaffold(
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  ValueListenableBuilder<String>(
                    valueListenable: _adim,
                    builder: (_, v, __) => Text('$v…  ($kSurum)',
                        style: TextStyle(fontSize: 12, color: Renk.soluk)),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bütün sayfaların çerçevesi: yan tutulan telefon, alttaki sistem çubuğu, tablet.
Widget ekranCercevesi(BuildContext context, Widget? child) =>
    yatayCerceve(context, Builder(builder: (c) => altGuvenli(c, tabletCerceve(c, child))))!;

/// Sistem gezinme çubuğunun altında kalan içeriği önler: tüm ekranlar (açılan sayfalar, alt sayfalar
/// dahil) çubuğun üstünde biter, altındaki şerit beyaz kalır.
/// Tablette (7"-10") ekranlar telefon düzeninde kalır; geniş ekranda içerik ortada en fazla
/// [tabletGenislik] genişlikte gösterilir ki kartlar ve listeler aşırı yayılmasın.
const tabletGenislik = 840.0;

Widget? tabletCerceve(BuildContext context, Widget? child) {
  if (child == null) return child;
  final mq = MediaQuery.of(context);
  if (mq.size.width <= tabletGenislik || yatayTelefon(context)) return child;
  return ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: Center(
      child: Container(
        width: tabletGenislik,
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: Renk.cizgi), end: BorderSide(color: Renk.cizgi)),
        ),
        child: MediaQuery(data: mq.copyWith(size: Size(tabletGenislik, mq.size.height)), child: child),
      ),
    ),
  );
}

Widget altGuvenli(BuildContext context, Widget? child) {
  final mq = MediaQuery.of(context);
  final alt = mq.viewPadding.bottom;
  if (alt <= 0 || child == null) return child ?? const SizedBox.shrink();
  return ColoredBox(
    color: Renk.yuzey,
    child: Padding(
      padding: EdgeInsets.only(bottom: alt),
      child: MediaQuery(
        data: mq.copyWith(
          padding: mq.padding.copyWith(bottom: 0),
          viewPadding: mq.viewPadding.copyWith(bottom: 0),
          // Klavye açıkken yükseklik gezinme çubuğunu da içerir; çift sayılmasın.
          viewInsets: mq.viewInsets.copyWith(
              bottom: (mq.viewInsets.bottom - alt).clamp(0.0, double.infinity)),
        ),
        child: child,
      ),
    ),
  );
}

class EmlakApp extends StatelessWidget {
  const EmlakApp({super.key, this.acilis = true, this.tur = false});

  /// True ise ana ekran açılınca karşılama sayfaları ve rehberli tur gösterilir.
  final bool tur;

  /// Web demosu animasyonu kendi içinde oynatır; telefonda animasyon önceden oynadığı için false.
  final bool acilis;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([L.dil, TemaModu.ornek]),
      builder: (context, _) => MaterialApp(
        title: L.t('main.compass_pro'),
        debugShowCheckedModeBanner: false,
        navigatorObservers: [_gozcu],
        // Dil değişince tüm ekranlar yeni metinlerle yeniden kurulsun diye anahtar dile bağlıdır.
        builder: (c, child) => TemaKoprusu(
            builder: (_) => KeyedSubtree(key: ValueKey(L.kod), child: ekranCercevesi(c, child))),
        theme: tasarimTemasi(),
        darkTheme: tasarimTemasi(koyu: true),
        themeMode: TemaModu.themeMode,
        locale: L.locale,
        supportedLocales: [for (final d in kDiller) Locale(d.kod)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: acilis
            ? AcilisKapisi(child: HomeShell(turBaslat: tur))
            : HomeShell(turBaslat: tur),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.turBaslat = false});

  /// İlk açılışta true: karşılama sayfaları ve rehberli tur gösterilir.
  final bool turBaslat;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _turAcik = false;
  // İlk açılışta karşılama sayfaları gelene kadar ana ekran görünmesin.
  late bool _acilisKapak = widget.turBaslat && !_turBuOturumdaBitti;

  // Dil değişince HomeShell yeniden kurulur; karşılama ve açılış sorusu aynı oturumda tekrar çıkmasın.
  static bool _turBuOturumdaBitti = false;
  static bool _acilisSorusuSoruldu = false;
  static bool _kfeGuncellendi = false;

  /// Her açılışta konut fiyat endeksini günceller; karşılama/tur bitince sonucu alttaki şeritte bildirir.
  Future<void> _kfeGuncelle() async {
    final r = await kfeGuncelle();
    while (mounted && (_turAcik || _acilisKapak)) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    final son = r.son;
    if (!mounted || son == null) return;
    final donem = DateFormat('LLLL y', L.intlYerel).format(DateTime(son.yil, son.ay));
    final metin = !r.basarili
        ? L.t('kfe_guncel.hata', {'donem': donem})
        : (r.yeniVeri
            ? L.t('kfe_guncel.guncellendi', {'donem': donem})
            : L.t('kfe_guncel.guncel', {'donem': donem}));
    (_uyarilar[_index].currentState ?? ScaffoldMessenger.of(context)).showSnackBar(
        SnackBar(content: Text(metin), duration: const Duration(seconds: 4)));
  }
  final _navAnahtari = GlobalKey(debugLabel: 'alt-menu');
  final _uyarilar = [for (final _ in _pages) GlobalKey<ScaffoldMessengerState>()];

  @override
  void initState() {
    super.initState();
    Gunluk.acilis('ana ekran kuruldu');
    turIstegi.addListener(_turuBaslat);
    TelIstemci.ornek.addListener(_silmeSor);
    EslesmeBaglantisi.ornek.bekleyen.addListener(_kameradanEsles);
    WidgetsBinding.instance.addPostFrameCallback((_) => _kameradanEsles());
    // Soru, ana ekran kurulmadan önceki ilk eşitlemede de çıkmış olabilir.
    WidgetsBinding.instance.addPostFrameCallback((_) => _silmeSor());
    if (widget.turBaslat && !_turBuOturumdaBitti) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _turuBaslat());
    }
    if (!_acilisSorusuSoruldu) unawaited(_acilisSorusu());
    if (!_kfeGuncellendi) {
      _kfeGuncellendi = true;
      unawaited(_kfeGuncelle());
      unawaited(Doviz.baslat());
    }
  }

  /// Karşılama/tur bittikten sonra: ilk açılışta saklama bilgisi, sonraki girişlerde gerekirse yedek sorusu.
  Future<void> _acilisSorusu() async {
    while (mounted && (_turAcik || _acilisKapak)) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    // Kameradan eşleşme sürerken araya girmez.
    while (mounted && (EslesmeBaglantisi.ornek.bekleyen.value != null || EslestirEkrani.acikMi)) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted || _acilisSorusuSoruldu) return;
    _acilisSorusuSoruldu = true;
    final s = context.read<AppState>();
    if (s.ayar['yedek_bilgi_goruldu'] != '1') {
      await s.setAyar('yedek_bilgi_goruldu', '1');
      if (mounted) await YedekUyari.bilgi(context);
      return;
    }
    // Kayıt yokken ya da yakın zamanda yedek alındıysa sorulmaz.
    final kayit = s.mulkler.length + s.musteriler.length + s.randevular.length;
    final soruldu = DateTime.tryParse(s.ayar['yedek_soruldu'] ?? '');
    if (!yedekHatirlatmaGerekli(s.sonYedek, DateTime.now(), kayit, soruldu: soruldu)) return;
    final evet = await YedekUyari.sor(context);
    await s.setAyar('yedek_soruldu', DateTime.now().toIso8601String());
    if (evet && mounted) {
      await Navigator.push(
          context, MaterialPageRoute<void>(builder: (_) => const ProfileScreen(yedegeGit: true)));
    }
  }

  @override
  void dispose() {
    turIstegi.removeListener(_turuBaslat);
    TelIstemci.ornek.removeListener(_silmeSor);
    EslesmeBaglantisi.ornek.bekleyen.removeListener(_kameradanEsles);
    super.dispose();
  }

  bool _eslesmeBekliyor = false;

  /// Karekod telefonun kamerasından okutuldu: karşılama ve tur bitince eşleştirme sayfası açılır.
  Future<void> _kameradanEsles() async {
    final b = EslesmeBaglantisi.ornek.bekleyen;
    if (_eslesmeBekliyor || !mounted || b.value == null) return;
    _eslesmeBekliyor = true;
    while (mounted && (_turAcik || _acilisKapak)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    _eslesmeBekliyor = false;
    final kod = b.value;
    if (!mounted || kod == null) return;
    b.value = null;
    if (EslestirEkrani.acikOlanaVer(kod)) return;
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EslestirEkrani(kod: kod))));
  }

  static bool _silmeSoruluyor = false;

  Future<void> _silmeSor() async {
    if (_silmeSoruluyor || !mounted || TelIstemci.ornek.silmeOnayi == null) return;
    _silmeSoruluyor = true;
    await topluSilmeSorusu(context, TelIstemci.ornek);
    _silmeSoruluyor = false;
  }

  Future<void> _turuBaslat() async {
    if (!mounted || _turAcik) return;
    setState(() => _index = 0);
    final ilk = _acilisKapak;
    final sonuc = await Navigator.of(context).push<KarsilamaSonucu>(
      ilk
          ? PageRouteBuilder<KarsilamaSonucu>(
              opaque: true,
              transitionDuration: Duration.zero,
              pageBuilder: (_, __, ___) => const KarsilamaSayfalari(),
            )
          : MaterialPageRoute<KarsilamaSonucu>(
              fullscreenDialog: true, builder: (_) => const KarsilamaSayfalari()),
    );
    if (!mounted) return;
    if (_acilisKapak) setState(() => _acilisKapak = false);
    if (sonuc == KarsilamaSonucu.turuBaslat) {
      setState(() => _turAcik = true);
    } else {
      _turuKapat();
    }
  }

  void _turuKapat() {
    _turBuOturumdaBitti = true;
    setState(() {
      _turAcik = false;
      _index = 0;
    });
    // Bir daha otomatik gösterilmesin (profilden yeniden başlatılabilir).
    context.read<AppState>().setAyar(kTurGorulduAnahtari, '1');
  }

  Rect? _navHedefi(RenderBox katman, int sira) {
    final r = anahtardanRect(_navAnahtari, katman);
    if (r == null) return null;
    if (r.height > r.width) {
      final h = r.height / _sekmeler.length; // yan tutulan telefonda menü solda
      return Rect.fromLTWH(r.left, r.top + h * sira, r.width, h).deflate(4);
    }
    final w = r.width / _sekmeler.length;
    return Rect.fromLTWH(r.left + w * sira, r.top, w, r.height).deflate(4);
  }

  // 11 adım: her adım kısa bir cümle ve simgeli özellik satırlarıyla o bölümün tüm özelliklerini gösterir.
  List<TurAdimi> get _turAdimlari => [
        TurAdimi(
          baslik: L.t('main.compass_pro_ya_hos_geldin'),
          aciklama: L.t('main.ana_ekrani_ve_alt_menuyu'),
          sekme: 0,
        ),
        TurAdimi(
          baslik: L.t('main.gunun_ozeti'),
          aciklama: L.t('t11.ozet_kart'),
          simge: Icons.wb_sunny_rounded,
          renk: const Color(0xFFF2A516),
          renk2: const Color(0xFFFFD04A),
          hedef: (k) => anahtardanRect(turKartAnahtari, k),
          kaydir: turKartAnahtari,
          sekme: 0,
          maddeler: [
            (Icons.currency_exchange_rounded, L.t('f.kur')),
            (Icons.touch_app_rounded, L.t('f.kaynak')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.profil_ve_ayarlar'),
          aciklama: L.t('t11.profil'),
          simge: Icons.person_rounded,
          renk: const Color(0xFF1D3B6E),
          renk2: const Color(0xFF3A66B5),
          hedef: (k) => anahtardanRect(turProfilAnahtari, k),
          kaydir: turKartAnahtari,
          sekme: 0,
          maddeler: [
            (Icons.account_circle_outlined, L.t('f.foto')),
            (Icons.badge_outlined, L.t('f.bilgi')),
            (Icons.backup_outlined, L.t('f.yedek')),
            (Icons.table_view_outlined, L.t('aktar.buton')),
            (Icons.toggle_on_outlined, L.t('f.modul')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.portfoyunun_ozeti'),
          aciklama: L.t('t11.bugun'),
          simge: Icons.insights_rounded,
          renk: const Color(0xFF0FA38A),
          renk2: const Color(0xFF3CD3B0),
          hedef: (k) => anahtardanRect(turOzetAnahtari, k),
          kaydir: turOzetAnahtari,
          sekme: 0,
          maddeler: [
            (Icons.explore_rounded, L.t('f.kesif')),
            (Icons.bolt_rounded, L.t('f.hizli')),
            (Icons.search_rounded, L.t('f.arama_genel')),
            (Icons.apps_rounded, L.t('f.kisayol')),
            (Icons.notifications_active_outlined, L.t('f.hatirlatici')),
            (Icons.thumb_up_alt_outlined, L.t('f.geri')),
            (Icons.hourglass_bottom_rounded, L.t('f.durgun')),
            (Icons.phone_callback_outlined, L.t('f.arama')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.ajanda'),
          aciklama: L.t('t11.ajanda'),
          simge: _sekmeler[1].simge,
          renk: _sekmeler[1].renk,
          renk2: _sekmeler[1].renk2,
          hedef: (k) => _navHedefi(k, 1),
          sekme: 1,
          maddeler: [
            (Icons.route_rounded, L.t('f.rota')),
            (Icons.event_outlined, L.t('f.takvim')),
            (Icons.thumb_up_alt_outlined, L.t('f.geri')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.portfoy'),
          aciklama: L.t('t11.portfoy'),
          simge: _sekmeler[2].simge,
          renk: _sekmeler[2].renk,
          renk2: _sekmeler[2].renk2,
          hedef: (k) => _navHedefi(k, 2),
          sekme: 2,
          maddeler: [
            (Icons.alarm_rounded, L.t('f.yetki')),
            (Icons.trending_down_rounded, L.t('f.fiyat')),
            (Icons.workspace_premium_outlined, L.t('f.altin')),
          ],
        ),
        TurAdimi(
          baslik: L.t('t11.detay_baslik'),
          aciklama: L.t('t11.detay'),
          simge: Icons.home_work_rounded,
          renk: _sekmeler[2].renk,
          renk2: _sekmeler[2].renk2,
          hedef: (k) => _navHedefi(k, 2),
          sekme: 2,
          maddeler: [
            (Icons.qr_code_2_rounded, L.t('tabela.buton')),
            (Icons.description_outlined, L.t('f.soz')),
            (Icons.summarize_outlined, L.t('rapor.buton')),
            (Icons.verified_user_outlined, L.t('deprem.baslik')),
            (Icons.radar_rounded, L.t('cevre.baslik')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.musteriler'),
          aciklama: L.t('t11.musteri'),
          simge: _sekmeler[3].simge,
          renk: _sekmeler[3].renk,
          renk2: _sekmeler[3].renk2,
          hedef: (k) => _navHedefi(k, 3),
          sekme: 3,
          maddeler: [
            (Icons.chat_outlined, L.t('f.wa')),
            (Icons.picture_as_pdf_outlined, L.t('f.pdf')),
            (Icons.visibility_outlined, L.t('f.gosterim')),
          ],
        ),
        TurAdimi(
          baslik: L.t('tur10.yabanci_baslik'),
          aciklama: L.t('tur10.yabanci_metin'),
          simge: Icons.public_rounded,
          renk: const Color(0xFF8E5CE0),
          renk2: const Color(0xFFB892FF),
          hedef: (k) => _navHedefi(k, 3),
          sekme: 3,
          maddeler: [
            (Icons.translate_rounded, L.t('f.dil')),
            (Icons.attach_money_rounded, L.t('f.doviz')),
            (Icons.flag_outlined, L.t('f.vatandas')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.araclar'),
          aciklama: L.t('t11.araclar'),
          simge: _sekmeler[4].simge,
          renk: _sekmeler[4].renk,
          renk2: _sekmeler[4].renk2,
          hedef: (k) => _navHedefi(k, 4),
          sekme: 4,
          maddeler: [
            (Icons.show_chart_rounded, L.t('f.piyasa')),
            (Icons.calculate_rounded, L.t('f.hesapla')),
            (Icons.directions_walk_rounded, L.t('f.saha')),
          ],
        ),
        TurAdimi(
          baslik: L.t('main.hazirsin'),
          aciklama: L.t('main.ilk_mulkunu_ya_da_musterini'),
          sekme: 0,
        ),
      ];

  static const _pages = <Widget>[
    TodayScreen(),
    PlanScreen(),
    PortfolioScreen(),
    CustomersScreen(),
    ToolsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final yatay = yatayTelefon(context);
    final iskelet = Scaffold(
      body: Row(children: [
        if (yatay) _YanMenu(key: _navAnahtari, secili: _index, onSec: (i) => setState(() => _index = i)),
        Expanded(
            key: const ValueKey('sayfalar'),
            child: KitapCevirici(
        index: _index,
        onChanged: (i) => setState(() => _index = i),
        // Turda sekme geçişleri anında olsun, hedef kutuları animasyonla kaymasın.
        kaydirma: !_turAcik,
        animasyon: !_turAcik,
        zemin: Renk.zemin,
        children: [
          for (var i = 0; i < _pages.length; i++)
            // Logo ve boş-ekran yazısı her sayfanın kendi zeminindedir: sayfayla birlikte çevrilir,
            // sekme değişince geç gelmez.
            Filigran(
              sayfaZemini: true,
              child: SekmeGorunurlugu(
                aktif: i == _index,
                // Dil değişince const sayfalar eski metinle kalmasın.
                // Arka sekmelerdeki ekle düğmeleri aynı geçiş etiketini taşır; yalnızca açık sekme katılsın.
                child: HeroMode(
                  enabled: i == _index,
                  // Her sekmenin uyarısı kendinde kalır: başka sekmeye taşınmaz, ekle düğmesini örtmez.
                  child: ScaffoldMessenger(
                    key: _uyarilar[i],
                    child: KeyedSubtree(key: ValueKey('${L.kod}-$i'), child: _pages[i]),
                  ),
                ),
              ),
            ),
        ],
      )),
      ]),
      // Builder: üst çentik payı Scaffold'da düşülmüş hâliyle alınsın, menünün üstünde boşluk kalmasın.
      bottomNavigationBar: yatay ? null : Builder(builder: (context) => MediaQuery(
        // Sistem yazı boyutu büyük olsa da sekme adları tek satırda kalsın.
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.0),
        ),
        child: NavigationBar(
        key: _navAnahtari,
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final (i, t) in _sekmeler.indexed)
            NavigationDestination(
              icon: YerineKay(
                  ad: 'menu-$i', sira: i, child: Icon(t.simge, color: t.renk.withValues(alpha: 0.85), size: 26)),
              selectedIcon: YerineKay(ad: 'menu-$i', sira: i, child: _SecilmisSimge(t)),
              label: t.ad,
            ),
        ],
      ),
      )),
    );
    if (!_turAcik && !_acilisKapak) return iskelet;
    return Stack(
      children: [
        iskelet,
        if (_acilisKapak) const Positioned.fill(child: ColoredBox(color: Color(0xFF0B2347))),
        if (_turAcik)
          Positioned.fill(
          child: TurKatmani(
            adimlar: _turAdimlari,
            onBitir: _turuKapat,
            onAdim: (i, adim) {
              final sekme = adim.sekme;
              if (sekme != null && sekme != _index) setState(() => _index = sekme);
            },
          ),
        ),
      ],
    );
  }
}

/// Yan tutulan telefonda alt menünün yerine solda duran menü.
class _YanMenu extends StatelessWidget {
  const _YanMenu({super.key, required this.secili, required this.onSec});
  final int secili;
  final ValueChanged<int> onSec;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).navigationBarTheme.backgroundColor ?? Renk.yuzey,
        child: SafeArea(
          right: Directionality.of(context) == TextDirection.rtl,
          left: Directionality.of(context) == TextDirection.ltr,
          child: SizedBox(
            width: 84,
            child: Column(children: [
              for (final (i, t) in _sekmeler.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == secili,
                    child: InkWell(
                      onTap: () => onSec(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        YerineKay(
                          ad: 'menu-$i',
                          sira: i,
                          child: SizedBox(
                            height: 32,
                            child: i == secili
                                ? _SecilmisSimge(t)
                                : Icon(t.simge, color: t.renk.withValues(alpha: 0.85), size: 26),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(t.ad,
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: i == secili ? Renk.lacivert : Renk.soluk)),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class _Sekme {
  const _Sekme(this.ad, this.simge, this.renk, this.renk2);
  final String ad;
  final IconData simge;
  final Color renk; // sekmenin ana rengi
  final Color renk2; // seçilince gradyanın ikinci rengi
}

/// Her sekmenin kendi rengi var: seçili değilken renkli dolu ikon, seçilince renkli gradyan kutu.
List<_Sekme> get _sekmeler => [
  _Sekme(L.t('main.bugun'), Icons.wb_sunny_rounded, Color(0xFFF2A516), Color(0xFFFFD04A)),
  _Sekme(L.t('main.ajanda'), Icons.event_available_rounded, Color(0xFF2F7BEA), Color(0xFF5AA7FF)),
  _Sekme(L.t('main.portfoy'), Icons.apartment_rounded, Color(0xFF0FA38A), Color(0xFF3CD3B0)),
  _Sekme(L.t('main.musteriler'), Icons.groups_rounded, Color(0xFF7B5CE0), Color(0xFFA98BFF)),
  _Sekme(L.t('main.araclar'), Icons.calculate_rounded, Color(0xFFE8604C), Color(0xFFFF9A6B)),
];

class _SecilmisSimge extends StatelessWidget {
  const _SecilmisSimge(this.t);
  final _Sekme t;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 32,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.renk, t.renk2],
        ),
        boxShadow: [BoxShadow(color: t.renk.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Icon(t.simge, color: Colors.white, size: 22),
    );
  }
}
