import 'package:flutter/material.dart';

import '../birimfiyat.dart';
import '../kfe_yukle.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart' show tl;

String donemMetni(String d) {
  final m = RegExp(r'^(\d{4})-Q(\d)$').firstMatch(d);
  return m != null ? '${m.group(1)} ${m.group(2)}. çeyrek' : '$d yıllık';
}

/// Haritada dokunulan nokta için TCMB verisine dayalı yaklaşık değer.
class DevletKarti extends StatelessWidget {
  const DevletKarti({
    super.key,
    required this.il,
    required this.otomatikIl,
    required this.tur,
    required this.islem,
    required this.m2,
    required this.onIl,
  });
  final String il;
  final bool otomatikIl;
  final String tur;
  final String islem;
  final double m2;
  final ValueChanged<String> onIl;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BirimFiyatVeri>(
      future: birimFiyatYukle(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final v = snap.data!;
        final t = devletTahmini(v, il: il, tur: tur, islem: islem, m2: m2);
        final kira = islem == 'kiralik';
        final birimEk = kira ? ' / m² / ay' : ' / m²';
        return Kart(
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Devlet verisine göre tahmini değer',
                style: TextStyle(
                    fontFamily: Yazi.serif,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Renk.lacivert)),
            const SizedBox(height: 8),
            Row(children: [
              const Text('Bölge: ', style: TextStyle(color: Renk.soluk)),
              DropdownButton<String>(
                value: v.iller.contains(il) ? il : null,
                isDense: true,
                underline: const SizedBox.shrink(),
                items: [
                  for (final i in v.iller) DropdownMenuItem(value: i, child: Text(i)),
                ],
                onChanged: (x) {
                  if (x != null) onIl(x);
                },
              ),
              const SizedBox(width: 8),
              if (otomatikIl)
                const Hap('konuma göre', ton: HapTonu.notr),
            ]),
            const SizedBox(height: 8),
            if (!t.tamam)
              Text(t.neden ?? '', style: const TextStyle(height: 1.4))
            else ...[
              if (t.toplam != null) ...[
                Text('${tl(t.toplamDusuk!)} – ${tl(t.toplamYuksek!)}',
                    style: Yazi.fiyat.copyWith(fontSize: 24)),
                const SizedBox(height: 2),
                Text('Orta değer: ${tl(t.toplam!)}${kira ? ' / ay' : ''} · ${m2.toStringAsFixed(0)} m²',
                    style: const TextStyle(fontSize: 13)),
              ] else
                Text('${tl(t.birim!)}$birimEk',
                    style: Yazi.fiyat.copyWith(fontSize: 24)),
              const SizedBox(height: 6),
              Text(
                  '${t.ilAdi} ortalaması: ${tl(t.birim!)}$birimEk · ${donemMetni(t.donem)}'
                  '${t.toplam == null ? '\nToplam değer için m² gir.' : ''}',
                  style: const TextStyle(fontSize: 13, height: 1.4)),
              if (t.turkiyeOrtalamasi)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                      'Bu il için TCMB serisi yok; Türkiye ortalaması kullanıldı.',
                      style: TextStyle(color: Renk.kirmizi, fontSize: 12, height: 1.4)),
                ),
              const SizedBox(height: 6),
              Text(
                  '${t.kaynak}. Bu il geneli bir ortalamadır; ilçe, mahalle, bina yaşı, '
                  'kat, manzara gibi farkları bilmez. Aralık, ortalamanın ±%20\'si olarak '
                  'koyduğum bir varsayımdır, ölçülmüş bir hata payı değildir.',
                  style: const TextStyle(color: Renk.soluk, fontSize: 12, height: 1.4)),
            ],
            const SizedBox(height: 6),
            const Text(
                'Kaynak: TCMB EVDS. TCMB yalnızca veri sağlayıcıdır, yorum ve hesap uygulamaya aittir. '
                'Ekspertiz veya yatırım tavsiyesi değildir.',
                style: TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4)),
          ]),
        );
      },
    );
  }
}
