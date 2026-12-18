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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  final db = await Db.open();
  final state = AppState(db);
  await state.load();

  final billing = BillingService(onProChanged: state.setPro);
  billing.init(); // Ürünler arka planda yüklenir; açılışı bekletmez.

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider<BillingService>.value(value: billing),
      ],
      child: const EmlakApp(),
    ),
  );
}

class EmlakApp extends StatelessWidget {
  const EmlakApp({super.key});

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
      home: const AcilisKapisi(child: HomeShell()),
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
