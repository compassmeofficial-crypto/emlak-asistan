import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ulke.dart';
import '../app_state.dart';
import '../l10n.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../tutar.dart';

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
    double k(Mulk m) => m.komisyonAnlasma ?? tahminiKomisyon(m, oran: oran, kiraAy: kiraAy, taraf: taraf);
    double kalan(Mulk m) => (k(m) - m.komisyonTahsil).clamp(0, double.infinity).toDouble();
    // Komisyonu girilmiş (anlaşma ya da tahsilat kaydı olan) işler alacak; girilmemişler tahmini bekleyen.
    bool girildi(Mulk m) => m.komisyonAnlasma != null || m.komisyonTahsil > 0;
    final tahsilToplam = isler.fold(0.0, (a, m) => a + m.komisyonTahsil);
    final alacaklar = [for (final m in isler) if (girildi(m) && kalan(m) > 0) m]
      ..sort((a, b) => (a.komisyonVade ?? DateTime(9999)).compareTo(b.komisyonVade ?? DateTime(9999)));
    final alacakToplam = alacaklar.fold(0.0, (a, m) => a + kalan(m));
    final tahminiler = [for (final m in isler) if (!girildi(m) && k(m) > 0) m];
    final tahminiToplam = tahminiler.fold(0.0, (a, m) => a + k(m));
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

    Widget tutarKutu(String baslik, double tutar, Color renk) => Expanded(
          child: Kart(
            margin: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(tl(tutar), style: Yazi.fiyat.copyWith(fontSize: 20, color: renk)),
              ),
            ]),
          ),
        );

    Future<void> tahsilatDuzenle(Mulk m) async {
      final anlasma = TextEditingController(text: tutarYaz(k(m)));
      final tahsil = TextEditingController(text: m.komisyonTahsil > 0 ? tutarYaz(m.komisyonTahsil) : '');
      DateTime? vade = m.komisyonVade;
      final tamam = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, yenile) => AlertDialog(
            title: Text(m.baslik, maxLines: 2, overflow: TextOverflow.ellipsis),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: anlasma,
                inputFormatters: const [TutarBicimi()],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: L.t('tahsil.anlasilan'), suffixText: Para.simge),
              ),
              TextField(
                controller: tahsil,
                inputFormatters: const [TutarBicimi()],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: L.t('tahsil.tahsil_edilen'), suffixText: Para.simge),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(L.t('tahsil.vade')),
                subtitle: Text(vade == null ? L.t('tahsil.vade_yok') : fmtDate(vade!)),
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: vade ?? DateTime.now().add(const Duration(days: 7)),
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (d != null) yenile(() => vade = d);
                },
              ),
            ]),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('profile.kaydet'))),
            ],
          ),
        ),
      );
      if (tamam != true) return;
      final y = Mulk.fromMap(m.toMap())
        ..komisyonAnlasma = tutarOku(anlasma.text) ?? k(m)
        ..komisyonTahsil = tutarOku(tahsil.text) ?? 0
        ..komisyonVade = vade;
      await s.saveMulk(y);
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
          if (s.modul('tahsilat')) Row(children: [
            tutarKutu(L.t('tahsil.tahsil_edilen'), tahsilToplam, const Color(0xFF16A34A)),
            const SizedBox(width: 8),
            tutarKutu(L.t('tahsil.alacak'), alacakToplam, const Color(0xFFDC2626)),
            const SizedBox(width: 8),
            tutarKutu(L.t('gelir.tahmini_bekleyen'), tahminiToplam, const Color(0xFFA9781F)),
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
          if (alacaklar.isNotEmpty && s.modul('tahsilat')) ...[
            SectionTitle(L.t('tahsil.alacaklar')),
            for (final m in alacaklar)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.payments_outlined, color: Color(0xFFDC2626)),
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(m.komisyonVade == null ? L.t('tahsil.vade_yok') : fmtDate(m.komisyonVade!)),
                trailing: Text(tl(kalan(m)),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFDC2626))),
                onTap: () => tahsilatDuzenle(m),
              ),
          ],
          if (tahminiler.isNotEmpty && s.modul('tahsilat')) ...[
            SectionTitle(L.t('gelir.tahmini_bekleyen')),
            for (final m in tahminiler)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.hourglass_empty_rounded, color: Color(0xFFA9781F)),
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${fmtDate(t(m))} · ${L.t('gelir.tahmini_alt')}', maxLines: 2),
                trailing: Text(tl(k(m)),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFA9781F))),
                onTap: () => tahsilatDuzenle(m),
              ),
          ],
          SectionTitle(L.t('gelir.son_isler')),
          if (isler.isEmpty)
            Text(L.t('gelir.bos'))
          else
            for (final m in isler.take(30))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${fmtDate(t(m))} · ${tl(m.kapanisFiyat!)}'
                    '${m.komisyonTahsil > 0 ? ' · ${L.t('tahsil.tahsil_edilen')}: ${tl(m.komisyonTahsil)}' : ''}'),
                trailing: Text(tl(k(m)), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () => tahsilatDuzenle(m),
              ),
        ],
      ),
    );
  }
}
