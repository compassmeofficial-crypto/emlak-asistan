import 'package:flutter/material.dart';

import 'app_state.dart';
import 'disa_aktar.dart';
import 'l10n.dart';
import 'models.dart';
import 'rota.dart';
import 'sahip_raporu.dart';
import 'screens/calculators_screen.dart';
import 'screens/customers_screen.dart' show MusteriFormScreen;
import 'screens/gelir_screen.dart';
import 'screens/kentsel_donusum_screen.dart';
import 'screens/kfe_screen.dart';
import 'screens/kira_screen.dart';
import 'screens/toplu_mesaj_screen.dart';
import 'screens/map_screen.dart';
import 'screens/piyasa_screen.dart';
import 'screens/plan_screen.dart' show RandevuFormu;
import 'screens/portfolio_screen.dart' show MulkFormScreen;
import 'screens/profile_screen.dart';
import 'screens/valuation_screen.dart';
import 'sozlesmeler.dart';
import 'tabela.dart';
import 'theme.dart';
import 'widgets.dart';

/// Uygulamadaki bütün araçların tek listesi: hızlı işlem menüsü, genel arama ve
/// Bugün ekranındaki kısayollar buradan beslenir.
class Arac {
  const Arac(this.id, this.anahtar, this.ikon, this.renk, this._ac);
  final String id;
  final String anahtar; // çeviri anahtarı
  final IconData ikon;
  final Color renk;
  final Future<void> Function(BuildContext context, AppState s) _ac;

  /// Bilgisayarda araç açılmadan önce sorulur (ofis yetkisi, ayrı sayfa); true dönerse araç açılmaz.
  /// Telefonda boştur.
  static bool Function(String id)? kapi;

  Future<void> ac(BuildContext context, AppState s) async {
    if (kapi?.call(id) ?? false) return;
    await _ac(context, s);
  }

  String get ad => L.t(anahtar);
}

Future<void> _git(BuildContext c, Widget w) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => w));

/// Aktif mülklerden birini seçtirir; mülk yoksa uyarır.
Future<Mulk?> mulkSec(BuildContext context, AppState s) async {
  final l = s.mulkler.where((m) => !m.kapandi).toList();
  if (l.isEmpty) {
    snack(context, L.t('arac.mulk_yok'));
    return null;
  }
  return showModalBottomSheet<Mulk>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(L.t('arac.mulk_sec'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final m in l)
                ListTile(
                  leading: const Icon(Icons.home_work_outlined),
                  title: Text(m.baslik),
                  subtitle: m.konum.isEmpty ? null : Text(m.konum),
                  onTap: () => Navigator.pop(ctx, m),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

final List<Arac> araclar = [
  Arac('yeni_mulk', 'arac.yeni_mulk', Icons.add_home_work_rounded, const Color(0xFF0FA38A),
      (c, s) => _git(c, const MulkFormScreen())),
  Arac('yeni_musteri', 'arac.yeni_musteri', Icons.person_add_alt_1_rounded, const Color(0xFF7B5CE0),
      (c, s) => _git(c, const MusteriFormScreen())),
  Arac('randevu', 'arac.randevu', Icons.event_available_rounded, const Color(0xFF2F7BEA),
      (c, s) => showModalBottomSheet<void>(
            context: c,
            isScrollControlled: true,
            showDragHandle: true,
            backgroundColor: Renk.zemin,
            builder: (_) => RandevuFormu(gun: DateTime.now()),
          )),
  Arac('degerleme', 'tools.hizli_degerleme', Icons.analytics_rounded, const Color(0xFF14A7C9),
      (c, s) => _git(c, const ValuationScreen())),
  Arac('rota', 'rota.baslik', Icons.route_rounded, const Color(0xFF3B82F6),
      (c, s) => Rota.goster(c, s, DateTime.now())),
  Arac('tabela', 'tabela.buton', Icons.qr_code_2_rounded, const Color(0xFFC8102E), (c, s) async {
    final m = await mulkSec(c, s);
    if (m != null && c.mounted) await Tabela.paylas(c, s, m);
  }),
  Arac('sozlesme', 'soz.sozlesmeler', Icons.description_rounded, const Color(0xFF8E5CE0), (c, s) async {
    final m = await mulkSec(c, s);
    if (m != null && c.mounted) await sozlesmeSec(c, m);
  }),
  Arac('sahip_raporu', 'rapor.buton', Icons.summarize_rounded, const Color(0xFF1E9E5A), (c, s) async {
    final m = await mulkSec(c, s);
    if (m != null && c.mounted) await SahipRaporu.paylas(c, s, m);
  }),
  Arac('piyasa', 'piyasa.sekme', Icons.show_chart_rounded, const Color(0xFFE8604C),
      (c, s) => _git(c, Scaffold(appBar: AppBar(title: Text(L.t('piyasa.sekme'))), body: const PiyasaSekmesi()))),
  Arac('kira_artisi', 'calculators.kira_artisi', Icons.trending_up_rounded, const Color(0xFFF2A516),
      (c, s) => _git(c, const CalculatorsScreen(baslangic: 7))),
  Arac('donusum', 'donusum.baslik', Icons.location_city_rounded, const Color(0xFF8E5CE0),
      (c, s) => _git(c, const KentselDonusumScreen())),
  Arac('kredi', 'tools.kredi_ve_taksit', Icons.account_balance_rounded, const Color(0xFF2F7BEA),
      (c, s) => _git(c, const CalculatorsScreen(baslangic: 3))),
  Arac('tapu', 'tools.tapu_harci_ve_masraf', Icons.receipt_long_rounded, const Color(0xFFF2A516),
      (c, s) => _git(c, const CalculatorsScreen(baslangic: 4))),
  Arac('komisyon', 'tools.komisyon', Icons.handshake_rounded, const Color(0xFFE0457B),
      (c, s) => _git(c, const CalculatorsScreen(baslangic: 0))),
  Arac('harita', 'tools.harita_ve_cevre_analizi', Icons.map_rounded, const Color(0xFF14A7C9),
      (c, s) => _git(c, const MapScreen())),
  Arac('gelir', 'gelir.baslik', Icons.payments_rounded, const Color(0xFF1E9E5A),
      (c, s) => _git(c, const GelirScreen())),
  Arac('kira', 'kira.baslik', Icons.key_rounded, const Color(0xFF0FA38A), (c, s) => _git(c, const KiraScreen())),
  Arac('toplu_mesaj', 'toplu.baslik', Icons.forum_rounded, const Color(0xFF1FA855),
      (c, s) => _git(c, const TopluMesajScreen())),
  Arac('kfe', 'tools.konut_fiyat_trendi', Icons.stacked_line_chart_rounded, const Color(0xFF7B5CE0),
      (c, s) => _git(c, const KfeScreen())),
  Arac('excel', 'aktar.buton', Icons.table_view_rounded, const Color(0xFF16A34A), (c, s) async {
    try {
      await DisaAktar.paylas(s);
    } catch (e) {
      if (c.mounted) snack(c, L.t('portfolio.paylasilamadi', {'hata': e}));
    }
  }),
  Arac('yedek', 'profile.yedek_al', Icons.backup_rounded, const Color(0xFF1D3B6E),
      (c, s) => _git(c, const ProfileScreen(yedegeGit: true))),
];

Arac? aracBul(String id) {
  for (final a in araclar) {
    if (a.id == id) return a;
  }
  return null;
}

/// Hızlı işlem menüsündeki işler.
const hizliIslemler = ['yeni_mulk', 'yeni_musteri', 'randevu', 'tabela', 'sozlesme', 'degerleme'];

/// Bugün ekranının varsayılan kısayolları.
const varsayilanKisayollar = ['yeni_mulk', 'yeni_musteri', 'randevu', 'degerleme', 'rota', 'piyasa', 'kira_artisi', 'tabela'];
const enCokKisayol = 8;

List<String> kisayollar(AppState s) {
  final k = s.ayar['kisayollar'];
  if (k == null) return varsayilanKisayollar;
  return [for (final id in k.split(',')) if (aracBul(id) != null) id];
}
