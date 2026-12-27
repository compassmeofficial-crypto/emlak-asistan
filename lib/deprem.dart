import 'package:flutter/material.dart';

import 'ulke.dart';
import 'l10n.dart';
import 'models.dart';

/// Bina yaşından yapım yılına göre deprem yönetmeliği dönemi (tahmini).
/// 2000 öncesi: yapı denetimi yok (4708 sayılı kanun 2001); 2001–2007: 1998 yönetmeliği;
/// 2008–2018: 2007 yönetmeliği; 2019 ve sonrası: 2018 Türkiye Bina Deprem Yönetmeliği.
enum DepremDonemi { eski, y1998, y2007, y2018 }

DepremDonemi? depremDonemi(Mulk m, {DateTime? simdi}) {
  if (Ulke.ispanya || !m.yapili || m.binaYasi < 0) return null; // Türk yönetmeliğine göre sınıflanır
  final yil = (simdi ?? DateTime.now()).year - m.binaYasi;
  if (yil < 2001) return DepremDonemi.eski;
  if (yil < 2008) return DepremDonemi.y1998;
  if (yil < 2019) return DepremDonemi.y2007;
  return DepremDonemi.y2018;
}

const depremRenk = {
  DepremDonemi.eski: Color(0xFFDC2626),
  DepremDonemi.y1998: Color(0xFFF59E0B),
  DepremDonemi.y2007: Color(0xFF84CC16),
  DepremDonemi.y2018: Color(0xFF16A34A),
};

String depremBaslik(DepremDonemi d) => L.t('deprem.${d.name}');
String depremAciklama(DepremDonemi d) => L.t('deprem.${d.name}_metin');

/// Mülk detayındaki deprem güvenliği kartı.
class DepremKarti extends StatelessWidget {
  const DepremKarti(this.mulk, {super.key});
  final Mulk mulk;

  @override
  Widget build(BuildContext context) {
    final d = depremDonemi(mulk);
    if (d == null) return const SizedBox.shrink();
    final r = depremRenk[d]!;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: r.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: r.withValues(alpha: 0.6)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: r, shape: BoxShape.circle),
          child: Icon(d == DepremDonemi.eski ? Icons.warning_amber_rounded : Icons.verified_user_rounded,
              color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(L.t('deprem.baslik'), style: TextStyle(color: r, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(depremBaslik(d), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 4),
            Text(depremAciklama(d), style: const TextStyle(fontSize: 13, height: 1.35)),
            const SizedBox(height: 4),
            Text(L.t('deprem.not'), style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
          ]),
        ),
      ]),
    );
  }
}
