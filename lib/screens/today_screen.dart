import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets.dart';
import 'customers_screen.dart';
import 'portfolio_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final due = s.hatirlaticilar
        .where((h) => !h.yapildi && h.zaman.isBefore(endOfToday))
        .toList();

    final expiring = s.mulkler
        .where((m) =>
            m.durum == 'aktif' &&
            m.yetkiBitis != null &&
            m.yetkiBitis!.difference(now).inDays <= 30)
        .toList()
      ..sort((a, b) => a.yetkiBitis!.compareTo(b.yetkiBitis!));

    final matches = <MapEntry<Mulk, int>>[];
    for (final m in s.mulkler.where((m) => m.durum == 'aktif')) {
      final n = s.eslesmelerMulk(m).where((r) => r.exact).length;
      if (n > 0) matches.add(MapEntry(m, n));
    }
    matches.sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: const Text('Bugün')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(fmtDate(now), style: Theme.of(context).textTheme.bodyMedium),
          const SectionTitle('Hatırlatıcılar'),
          if (due.isEmpty)
            const Text('Bugün için bekleyen hatırlatıcı yok.')
          else
            for (final h in due)
              Card(
                child: CheckboxListTile(
                  value: h.yapildi,
                  onChanged: (_) => s.toggleHatirlatici(h),
                  title: Text(h.metin),
                  subtitle: Text(
                      '${s.musteriById(h.musteriId)?.ad ?? 'Genel'} · ${fmtDateTime(h.zaman)}'
                      '${h.zaman.isBefore(now) ? ' · gecikti' : ''}'),
                  secondary: h.musteriId == null
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      MusteriDetailScreen(id: h.musteriId!))),
                        ),
                ),
              ),
          const SectionTitle('Yetki süresi dolacak mülkler (30 gün)'),
          if (expiring.isEmpty)
            const Text('Yaklaşan yetki bitişi yok.')
          else
            for (final m in expiring)
              Card(
                child: ListTile(
                  title: Text(m.baslik),
                  subtitle: Text('Bitiş: ${fmtDate(m.yetkiBitis!)}'
                      '${m.yetkiBitis!.isBefore(now) ? ' · süresi doldu' : ''}'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: m.id!))),
                ),
              ),
          const SectionTitle('Müşteri eşleşmesi olan mülkler'),
          if (matches.isEmpty)
            const Text('Eşleşme yok. Müşterilere talep ekleyince burada görünür.')
          else
            for (final e in matches.take(5))
              Card(
                child: ListTile(
                  title: Text(e.key.baslik),
                  subtitle: Text('${e.value} müşteri talebine uyuyor'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: e.key.id!))),
                ),
              ),
        ],
      ),
    );
  }
}
