import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';

/// Kapanan bir işin tahmini komisyonu (KDV hariç).
/// Satışta kapanış bedeli × oran × taraf, kirada aylık kira × kira sayısı × taraf.
double tahminiKomisyon(Mulk m, {required double oran, required double kiraAy, required int taraf}) {
  final f = m.kapanisFiyat ?? 0;
  if (f <= 0) return 0;
  final kira = m.durum == 'kiralandi' || m.islem == 'kiralik';
  return (kira ? f * kiraAy : f * oran / 100) * taraf;
}

/// Kapanan işlerden tahmini komisyon kazancı: bu ay, bu yıl, toplam.
class GelirScreen extends StatelessWidget {
  const GelirScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final oran = double.tryParse(s.ayar['gelir_oran'] ?? '') ?? 2;
    final kiraAy = double.tryParse(s.ayar['gelir_kira_ay'] ?? '') ?? 1;
    final taraf = int.tryParse(s.ayar['gelir_taraf'] ?? '') ?? 1;
    final simdi = DateTime.now();
    final isler = [
      for (final m in s.mulkler)
        if (m.kapandi && (m.kapanisFiyat ?? 0) > 0) m
    ]..sort((a, b) => (b.kapanisTarih ?? b.olusturma).compareTo(a.kapanisTarih ?? a.olusturma));
    double k(Mulk m) => tahminiKomisyon(m, oran: oran, kiraAy: kiraAy, taraf: taraf);
    DateTime t(Mulk m) => m.kapanisTarih ?? m.olusturma;
    final buAy = isler.where((m) => t(m).year == simdi.year && t(m).month == simdi.month);
    final buYil = isler.where((m) => t(m).year == simdi.year);
    double topla(Iterable<Mulk> l) => l.fold(0.0, (a, m) => a + k(m));

    Widget kutu(String baslik, Iterable<Mulk> l) => Expanded(
          child: Kart(
            margin: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(tl(topla(l)), style: Yazi.fiyat.copyWith(fontSize: 20)),
              ),
              Text(L.t('gelir.islem_n', {'n': l.length}),
                  style: TextStyle(color: Renk.soluk, fontSize: 12)),
            ]),
          ),
        );

    Widget ayar(String etiket, String deger, VoidCallback onTap) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(etiket),
          trailing: Text(deger, style: const TextStyle(fontWeight: FontWeight.w700)),
          onTap: onTap,
        );

    Future<void> sayiSor(String anahtar, String etiket, double mevcut) async {
      final c = TextEditingController(text: mevcut.toString().replaceAll(RegExp(r'\.0$'), ''));
      final r = await showDialog<double>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(etiket),
          content: TextField(
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx, parseNum(c.text)),
                child: Text(L.t('profile.kaydet'))),
          ],
        ),
      );
      if (r != null && r >= 0) await s.setAyar(anahtar, '$r');
    }

    return Scaffold(
      appBar: AppBar(title: Text(L.t('gelir.baslik'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            kutu(L.t('gelir.bu_ay'), buAy),
            const SizedBox(width: 8),
            kutu(L.t('gelir.bu_yil'), buYil),
            const SizedBox(width: 8),
            kutu(L.t('gelir.toplam'), isler),
          ]),
          const SizedBox(height: 8),
          Text(L.t('gelir.not'), style: TextStyle(color: Renk.soluk, fontSize: 12)),
          const SizedBox(height: 8),
          ayar(L.t('gelir.oran'), '%${oran.toString().replaceAll(RegExp(r'\.0$'), '')}',
              () => sayiSor('gelir_oran', L.t('gelir.oran'), oran)),
          ayar(L.t('gelir.kira_ay'), kiraAy.toString().replaceAll(RegExp(r'\.0$'), ''),
              () => sayiSor('gelir_kira_ay', L.t('gelir.kira_ay'), kiraAy)),
          ayar(L.t('gelir.taraf'), taraf == 2 ? L.t('gelir.iki_taraf') : L.t('gelir.tek_taraf'),
              () => s.setAyar('gelir_taraf', taraf == 2 ? '1' : '2')),
          SectionTitle(L.t('gelir.son_isler')),
          if (isler.isEmpty)
            Text(L.t('gelir.bos'))
          else
            for (final m in isler.take(30))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${fmtDate(t(m))} · ${tl(m.kapanisFiyat!)}'),
                trailing: Text(tl(k(m)), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
        ],
      ),
    );
  }
}
