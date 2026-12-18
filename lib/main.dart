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
  static const _animasyonSuresi = Duration(milliseconds: 2400);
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
    // Animasyon en az süresi kadar sürsün, veri daha geç gelirse onu bekle.
    final sonuc = await Future.wait([veri, Future<void>.delayed(_animasyonSuresi)]);
    return sonuc.first as (AppState, BillingService);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(AppState, BillingService)>(
      future: _hazir,
      builder: (context, snap) {
        if (snap.hasData) {
          final (state, billing) = snap.data!;
          return MultiProvider(
            providers: [
              ChangeNotifierProvider<AppState>.value(value: state),
              ChangeNotifierProvider<BillingService>.value(value: billing),
            ],
            child: const EmlakApp(acilis: false),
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
          theme: tasarimTemasi(),
          home: const AcilisKapisi(
            sure: _animasyonSuresi,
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

class EmlakApp extends StatelessWidget {
  const EmlakApp({super.key, this.acilis = true});

  /// Web demosu animasyonu kendi içinde oynatır; telefonda animasyon önceden oynadığı için false.
  final bool acilis;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Emlak Asistan',
      debugShowCheckedModeBanner: false,
      theme: tasarimTemasi(),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: acilis ? const AcilisKapisi(child: HomeShell()) : const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = <Widget>[
    TodayScreen(),
    PlanScreen(),
    PortfolioScreen(),
    CustomersScreen(),
    ToolsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), label: 'Bugün'),
          NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Plan'),
          NavigationDestination(icon: Icon(Icons.home_work_outlined), label: 'Portföy'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Müşteriler'),
          NavigationDestination(icon: Icon(Icons.calculate_outlined), label: 'Araçlar'),
        ],
      ),
    );
  }
}
