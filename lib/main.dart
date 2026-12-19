import 'filigran.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'db.dart';
import 'screens/acilis_ekrani.dart';
import 'screens/customers_screen.dart';
import 'screens/portfolio_screen.dart';
import 'screens/plan_screen.dart';
import 'screens/today_screen.dart';
import 'tur.dart';
import 'screens/tools_screen.dart';
import 'services/billing.dart';
import 'theme.dart';

/// Derleme numarası (APK'yı derleyen iş akışı doldurur; yerelde "yerel").
const kSurum = String.fromEnvironment('SURUM', defaultValue: 'yerel');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  final _adim = ValueNotifier<String>('Başlıyor');

  Future<T> _sureli<T>(String ad, Future<T> is_) {
    _adim.value = ad;
    return is_.timeout(const Duration(seconds: 20),
        onTimeout: () => throw StateError('"$ad" adımı 20 sn içinde bitmedi'));
  }

  Future<(AppState, BillingService)> _yukle() async {
    final veri = () async {
      await _sureli('Tarih biçimleri', initializeDateFormatting('tr_TR'));
      final db = await _sureli('Veritabanı açılıyor', Db.open());
      final state = AppState(db);
      await _sureli('Veriler okunuyor', state.load());
      _adim.value = 'Satın alma servisi';
      final billing = BillingService(onProChanged: state.setPro);
      billing.init(); // Ürünler arka planda yüklenir.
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
                  child: SelectableText('Uygulama açılamadı (derleme $kSurum):\n${snap.error}'),
                ),
              ),
            ),
          );
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: altGuvenli,
          theme: tasarimTemasi(),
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
                    builder: (_, v, __) => Text('$v…  (derleme $kSurum)',
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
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

/// Sistem gezinme çubuğunun altında kalan içeriği önler: tüm ekranlar (açılan sayfalar, alt sayfalar
/// dahil) çubuğun üstünde biter, altındaki şerit beyaz kalır.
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
    return MaterialApp(
      title: 'Compass Pro',
      debugShowCheckedModeBanner: false,
      builder: altGuvenli,
      theme: tasarimTemasi(),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: acilis
          ? AcilisKapisi(child: HomeShell(turBaslat: tur))
          : HomeShell(turBaslat: tur),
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
  late bool _acilisKapak = widget.turBaslat;
  final _navAnahtari = GlobalKey(debugLabel: 'alt-menu');

  @override
  void initState() {
    super.initState();
    turIstegi.addListener(_turuBaslat);
    if (widget.turBaslat) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _turuBaslat());
    }
  }

  @override
  void dispose() {
    turIstegi.removeListener(_turuBaslat);
    super.dispose();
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
    final w = r.width / _sekmeler.length;
    return Rect.fromLTWH(r.left + w * sira, r.top, w, r.height).deflate(4);
  }

  List<TurAdimi> get _turAdimlari => [
        const TurAdimi(
          baslik: 'Compass Pro\'ya hoş geldin',
          aciklama: 'Ana ekranı ve alt menüyü 1 dakikada birlikte gezelim. İstediğin an "Geç" diyebilirsin.',
          sekme: 0,
        ),
        TurAdimi(
          baslik: 'Günün özeti',
          aciklama: 'Saat, tarih ve sıradaki randevun tek kartta, her an gözünün önünde.',
          simge: Icons.wb_sunny_rounded,
          renk: const Color(0xFFF2A516),
          renk2: const Color(0xFFFFD04A),
          hedef: (k) => anahtardanRect(turKartAnahtari, k),
          sekme: 0,
        ),
        TurAdimi(
          baslik: 'Profil ve ayarlar',
          aciklama: 'Ad ve ofis bilgilerini, PDF sunum başlığını ve veri kaynaklarını buradan yönet. Turu da buradan yeniden izleyebilirsin.',
          simge: Icons.person_rounded,
          renk: const Color(0xFF1D3B6E),
          renk2: const Color(0xFF3A66B5),
          hedef: (k) => anahtardanRect(turProfilAnahtari, k),
          sekme: 0,
        ),
        TurAdimi(
          baslik: 'Portföyünün özeti',
          aciklama: 'Aktif mülk, müşteri sayın ve yetki süresi biten mülkler tek bakışta.',
          simge: Icons.insights_rounded,
          renk: const Color(0xFF0FA38A),
          renk2: const Color(0xFF3CD3B0),
          hedef: (k) => anahtardanRect(turOzetAnahtari, k),
          sekme: 0,
        ),
        TurAdimi(
          baslik: 'Ajanda',
          aciklama: 'Randevularını günlük ve haftalık gör. Yana kaydırarak günler arasında geç, "Randevu" düğmesiyle yenisini ekle.',
          simge: _sekmeler[1].simge,
          renk: _sekmeler[1].renk,
          renk2: _sekmeler[1].renk2,
          hedef: (k) => _navHedefi(k, 1),
          sekme: 1,
        ),
        TurAdimi(
          baslik: 'Portföy',
          aciklama: 'Mülklerini ekle, durumlarını ve yetki sürelerini takip et. Her mülk için uyan müşteri taleplerini gör.',
          simge: _sekmeler[2].simge,
          renk: _sekmeler[2].renk,
          renk2: _sekmeler[2].renk2,
          hedef: (k) => _navHedefi(k, 2),
          sekme: 2,
        ),
        TurAdimi(
          baslik: 'Müşteriler',
          aciklama: 'Aday, alıcı ve satıcıları kaydet. Taleplerini gir, görüşmelerini not et, hatırlatıcı kur.',
          simge: _sekmeler[3].simge,
          renk: _sekmeler[3].renk,
          renk2: _sekmeler[3].renk2,
          hedef: (k) => _navHedefi(k, 3),
          sekme: 3,
        ),
        TurAdimi(
          baslik: 'Araçlar',
          aciklama: 'Hızlı değerleme, harita ve çevre analizi, konut fiyat trendi; kredi, tapu harcı ve komisyon hesaplayıcıları.',
          simge: _sekmeler[4].simge,
          renk: _sekmeler[4].renk,
          renk2: _sekmeler[4].renk2,
          hedef: (k) => _navHedefi(k, 4),
          sekme: 4,
        ),
        const TurAdimi(
          baslik: 'Hazırsın!',
          aciklama: 'İlk mülkünü ya da müşterini ekleyerek başlayabilirsin. Turu istediğin zaman Profil ekranından tekrar açabilirsin.',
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
    final iskelet = Scaffold(
      body: Filigran(
        child: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < _pages.length; i++)
              SekmeGorunurlugu(aktif: i == _index, child: _pages[i]),
          ],
        ),
      ),
      bottomNavigationBar: MediaQuery(
        // Sistem yazı boyutu büyük olsa da sekme adları tek satırda kalsın.
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.0),
        ),
        child: NavigationBar(
        key: _navAnahtari,
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final t in _sekmeler)
            NavigationDestination(
              icon: Icon(t.simge, color: t.renk.withValues(alpha: 0.85), size: 26),
              selectedIcon: _SecilmisSimge(t),
              label: t.ad,
            ),
        ],
      ),
      ),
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

class _Sekme {
  const _Sekme(this.ad, this.simge, this.renk, this.renk2);
  final String ad;
  final IconData simge;
  final Color renk; // sekmenin ana rengi
  final Color renk2; // seçilince gradyanın ikinci rengi
}

/// Her sekmenin kendi rengi var: seçili değilken renkli dolu ikon, seçilince renkli gradyan kutu.
const _sekmeler = [
  _Sekme('Bugün', Icons.wb_sunny_rounded, Color(0xFFF2A516), Color(0xFFFFD04A)),
  _Sekme('Ajanda', Icons.event_available_rounded, Color(0xFF2F7BEA), Color(0xFF5AA7FF)),
  _Sekme('Portföy', Icons.apartment_rounded, Color(0xFF0FA38A), Color(0xFF3CD3B0)),
  _Sekme('Müşteriler', Icons.groups_rounded, Color(0xFF7B5CE0), Color(0xFFA98BFF)),
  _Sekme('Araçlar', Icons.calculate_rounded, Color(0xFFE8604C), Color(0xFFFF9A6B)),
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
