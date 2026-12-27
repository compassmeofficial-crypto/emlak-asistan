import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../arac_kaydi.dart';
import '../l10n.dart';
import '../matching.dart' show trContains;
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'customers_screen.dart' show MusteriDetailScreen;
import 'portfolio_screen.dart' show MulkDetailScreen;

/// Genel arama: yazdıkça araçlar, mülkler ve müşteriler birlikte süzülür.
class AramaScreen extends StatefulWidget {
  const AramaScreen({super.key});

  @override
  State<AramaScreen> createState() => _AramaScreenState();
}

class _AramaScreenState extends State<AramaScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Widget _baslik(String t, int n) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Row(children: [
          const SizedBox(width: 4, height: 18, child: AltinCizgi()),
          const SizedBox(width: 8),
          Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: Renk.lacivert)),
          const SizedBox(width: 6),
          Text('$n', style: TextStyle(color: Renk.soluk)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _q.text.trim();
    final arac = q.isEmpty ? araclar : [for (final a in araclar) if (trContains(a.ad, q)) a];
    final mulk = q.isEmpty
        ? const []
        : [
            for (final m in s.mulkler)
              if (trContains('${m.baslik} ${m.konum} ${m.sokak} ${m.notlar} ${m.ada} ${m.parsel}', q)) m
          ];
    final musteri = q.isEmpty
        ? const []
        : [for (final k in s.musteriler) if (trContains('${k.ad} ${k.telefon} ${k.notlar}', q)) k];
    final bos = arac.isEmpty && mulk.isEmpty && musteri.isEmpty;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: L.t('arama.ipucu'),
            border: InputBorder.none,
            filled: false,
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_q.clear),
                  ),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 24), children: [
        if (bos)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(L.t('arama.sonuc_yok'), style: TextStyle(color: Renk.soluk))),
          ),
        if (mulk.isNotEmpty) ...[
          _baslik(L.t('arama.mulkler'), mulk.length),
          for (final m in mulk.take(30))
            Kart(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
              margin: const EdgeInsets.only(bottom: 6),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MulkDetailScreen(id: m.id!))),
              child: ListTile(
                leading: const Icon(Icons.home_work_rounded, color: Color(0xFF0FA38A)),
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([m.konum, if (m.fiyat > 0) tl(m.fiyat)].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
        ],
        if (musteri.isNotEmpty) ...[
          _baslik(L.t('main.musteriler'), musteri.length),
          for (final k in musteri.take(30))
            Kart(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
              margin: const EdgeInsets.only(bottom: 6),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MusteriDetailScreen(id: k.id!))),
              child: ListTile(
                leading: const Icon(Icons.person_rounded, color: Color(0xFF7B5CE0)),
                title: Text(k.ad),
                subtitle: k.telefon.isEmpty ? null : Text(L.numara(k.telefon)),
              ),
            ),
        ],
        if (arac.isNotEmpty) ...[
          _baslik(L.t('tools.araclar'), arac.length),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in arac)
              ActionChip(
                avatar: Icon(a.ikon, size: 18, color: a.renk),
                label: Text(a.ad),
                onPressed: () => a.ac(context, s),
              ),
          ]),
        ],
      ]),
    );
  }
}
