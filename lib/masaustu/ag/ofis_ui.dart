import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n.dart';
import '../../models.dart';
import '../../widgets.dart';
import '../gelir.dart' show Komisyon;
import '../ortak.dart';
import 'ag_motor.dart';

/// Kapanan işte komisyonun kime ne kadar düştüğü: portföyü getiren, satışı yapan, kalanı ofis.
Future<void> komisyonPaylasimi(BuildContext context, Komisyon kom, Mulk m) async {
  final ag = AgMotor.ornek;
  final kisiler = {ag.ben: ag.benAd, ...ag.adlar};
  final eski = ag.komisyonlar[m.id];
  var getiren = eski?.getiren ?? ag.kimin('mulk', m.id);
  var satan = eski?.satan ?? ag.kimin('mulk', m.id);
  final gp = TextEditingController(text: (eski?.getirenPay ?? 25).toStringAsFixed(0));
  final sp = TextEditingController(text: (eski?.satanPay ?? 25).toStringAsFixed(0));
  final tutar = kom.tutar(m);
  await showDialog<void>(
    context: context,
    builder:
        (ctx) => StatefulBuilder(
          builder: (ctx, yenile) {
            final g = double.tryParse(gp.text) ?? 0, s = double.tryParse(sp.text) ?? 0;
            final ofis = 100 - g - s;
            Widget satir(String etiket, String secili, ValueChanged<String> onSec, TextEditingController c) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(width: 130, child: Text(etiket)),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: kisiler.containsKey(secili) ? secili : null,
                      isExpanded: true,
                      items: [
                        for (final e in kisiler.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value.isEmpty ? e.key : e.value)),
                      ],
                      onChanged: (v) => yenile(() => onSec(v ?? '')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 70,
                    child: TextField(
                      controller: c,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(suffixText: '%'),
                      onChanged: (_) => yenile(() {}),
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: Text(kisaTl(tutar * (double.tryParse(c.text) ?? 0) / 100), textAlign: TextAlign.right),
                  ),
                ],
              ),
            );
            return AlertDialog(
              title: Text('${L.t('ofis.paylasim')} · ${m.baslik}'),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(L.t('ofis.paylasim_alt', {'tutar': tl(tutar)})),
                    const SizedBox(height: 12),
                    satir(L.t('ofis.getiren'), getiren, (v) => getiren = v, gp),
                    satir(L.t('ofis.satan'), satan, (v) => satan = v, sp),
                    Row(
                      children: [
                        SizedBox(width: 130, child: Text(L.t('ofis.ofis_payi'))),
                        const Spacer(),
                        Text(
                          '%${ofis.toStringAsFixed(0)}',
                          style: TextStyle(fontWeight: FontWeight.w800, color: ofis < 0 ? Colors.red : null),
                        ),
                        SizedBox(width: 100, child: Text(kisaTl(tutar * ofis / 100), textAlign: TextAlign.right)),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('ofis.vazgec'))),
                FilledButton(
                  onPressed:
                      ofis < 0 || g < 0 || s < 0
                          ? null
                          : () async {
                            await ag.komisyonKaydet(m.id!, getiren, satan, g, s);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                  child: Text(L.t('ag.kaydet')),
                ),
              ],
            );
          },
        ),
  );
  gp.dispose();
  sp.dispose();
}

/// Kişinin bu ayki hedefi ve ilerlemesi (hedef yoksa boş).
class HedefSatiri extends StatelessWidget {
  const HedefSatiri({super.key, required this.kullanici});
  final String kullanici;
  @override
  Widget build(BuildContext context) {
    final ag = context.watch<AgMotor>();
    final ay = DateTime.now();
    final h = ag.hedef(kullanici, ay);
    if (h == null) return const SizedBox.shrink();
    final i = ag.ayIlerleme(kullanici, ay);
    Widget cubuk(String etiket, int v, int hedef, Color renk) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(etiket, style: const TextStyle(color: MR.soluk, fontSize: 11)),
              const Spacer(),
              Text('$v/$hedef', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: hedef <= 0 ? 0 : (v / hedef).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.07),
              color: renk,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 34),
      child: Row(
        children: [
          if (h.portfoy > 0) cubuk(L.t('main.portfoy'), i.portfoy, h.portfoy, MR.yesil),
          if (h.portfoy > 0 && h.satis > 0) const SizedBox(width: 14),
          if (h.satis > 0) cubuk(L.t('ag.satis'), i.satis, h.satis, MR.altin),
        ],
      ),
    );
  }
}

/// Yönetici: kişinin bu ayki hedefini belirler.
Future<void> hedefPenceresi(BuildContext context, String kullanici) async {
  final ag = AgMotor.ornek;
  final ay = DateTime.now();
  final h = ag.hedef(kullanici, ay);
  final p = TextEditingController(text: '${h?.portfoy ?? 0}');
  final s = TextEditingController(text: '${h?.satis ?? 0}');
  await showDialog<void>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(
            L.t('ofis.hedef_baslik', {'ad': ag.ad(kullanici), 'ay': DateFormat('MMMM y', L.intlYerel).format(ay)}),
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: p,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: L.t('ofis.hedef_portfoy')),
                ),
                TextField(
                  controller: s,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: L.t('ofis.hedef_satis')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('ofis.vazgec'))),
            FilledButton(
              onPressed: () async {
                await ag.hedefKaydet(kullanici, ay, int.tryParse(p.text) ?? 0, int.tryParse(s.text) ?? 0);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(L.t('ag.kaydet')),
            ),
          ],
        ),
  );
  p.dispose();
  s.dispose();
}

/// Mülk ayrıntısında: anahtar kimde, kaç gündür; al / ofise teslim et ve son hareketler.
class AnahtarSatiri extends StatelessWidget {
  const AnahtarSatiri({super.key, required this.mulk});
  final int? mulk;
  @override
  Widget build(BuildContext context) {
    final ag = context.watch<AgMotor>();
    if (!ag.ofis || mulk == null) return const SizedBox.shrink();
    final kimde = ag.anahtarKimde(mulk);
    final gecmis = (ag.anahtarlar[mulk] ?? const []).take(3).toList();
    final f = DateFormat('d MMM HH:mm', L.intlYerel);
    String gun(DateTime z) {
      final g = DateTime.now().difference(z).inDays;
      return g == 0 ? L.t('ofis.bugun') : L.t('ofis.n_gundur', {'n': g});
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(Icons.key_rounded, color: kimde == null ? MR.soluk : const Color(0xFFFDE68A), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: [
                for (final e in gecmis) '${f.format(e.zaman)} · ${ag.ad(e.kim)} · ${L.t('ofis.anahtar_${e.islem}')}',
              ].join('\n'),
              child: Text(
                kimde == null
                    ? L.t('ofis.anahtar_ofiste')
                    : L.t('ofis.anahtar_kimde', {'ad': ag.ad(kimde.kim), 'sure': gun(kimde.zaman)}),
                style: TextStyle(
                  color: kimde == null ? MR.ikincil : const Color(0xFFFDE68A),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          if (kimde?.kim != ag.ben)
            TextButton(
              onPressed: () => ag.anahtarIslem(mulk!, 'aldi'),
              child: Text(
                L.t('ofis.anahtari_aldim'),
                style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800),
              ),
            ),
          if (kimde != null)
            TextButton(
              onPressed: () => ag.anahtarIslem(mulk!, 'teslim'),
              child: Text(
                L.t('ofis.teslim_edildi'),
                style: const TextStyle(color: MR.ikincil, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
