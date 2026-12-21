import 'package:flutter/material.dart';

import 'app_state.dart';
import 'l10n.dart';
import 'models.dart';

/// Gösterim sonrası müşteri ilgisi: sıcak, ılık, soğuk.
const ilgiTurleri = ['sicak', 'ilik', 'soguk'];
const _simge = {'sicak': '🔥', 'ilik': '🙂', 'soguk': '❄️'};
const _renk = {'sicak': Color(0xFFEF4444), 'ilik': Color(0xFFF59E0B), 'soguk': Color(0xFF3B82F6)};

String ilgiAdi(String ilgi) => '${_simge[ilgi] ?? ''} ${L.t('ilgi.$ilgi')}'.trim();

/// Küçük renkli ilgi etiketi.
class IlgiRozeti extends StatelessWidget {
  const IlgiRozeti(this.ilgi, {super.key});
  final String ilgi;

  @override
  Widget build(BuildContext context) {
    final r = _renk[ilgi] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: r.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: r.withValues(alpha: 0.6)),
      ),
      child: Text(ilgiAdi(ilgi), style: TextStyle(color: r, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// "Gösterim nasıl geçti?" penceresi: ilgi seçilir, isteğe bağlı not yazılır, randevuya kaydedilir.
Future<void> geriBildirimSor(BuildContext context, AppState s, Randevu r, {String? ilk}) async {
  var secim = ilk ?? (r.ilgi.isEmpty ? 'ilik' : r.ilgi);
  final not = TextEditingController(text: r.geriNot);
  final tamam = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, yenile) => AlertDialog(
        title: Text(L.t('gb.baslik')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.gorunenBaslik, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final i in ilgiTurleri)
                ChoiceChip(
                  label: Text(ilgiAdi(i)),
                  selected: secim == i,
                  onSelected: (_) => yenile(() => secim = i),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: not,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(labelText: L.t('gb.not')),
            ),
          ],
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('profile.kaydet'))),
        ],
      ),
    ),
  );
  if (tamam != true) return;
  r
    ..ilgi = secim
    ..geriNot = not.text.trim();
  await s.saveRandevu(r);
}
