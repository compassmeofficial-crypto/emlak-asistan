import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'db.dart';
import 'screens/customers_screen.dart';
import 'screens/portfolio_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/today_screen.dart';
import 'screens/tools_screen.dart';
import 'services/billing.dart';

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
  const EmlakApp({super.key, this.fontFamily});

  /// Web demosunda Türkçe karakterli yerel yazı tipi için kullanılır.
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Emlak Asistan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F766E),
        useMaterial3: true,
        fontFamily: fontFamily,
      ),
      home: const HomeShell(),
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
    PortfolioScreen(),
    CustomersScreen(),
    ToolsScreen(),
    ProfileScreen(),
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
          NavigationDestination(icon: Icon(Icons.home_work_outlined), label: 'Portföy'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Müşteriler'),
          NavigationDestination(icon: Icon(Icons.calculate_outlined), label: 'Araçlar'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profil'),
        ],
      ),
    );
  }
}
