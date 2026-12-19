import '../l10n.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../fiyat_konum.dart';
import '../kfe.dart';
import '../kfe_yukle.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';

String _yuzde(double d, {bool isaret = true}) =>
    '${isaret && d >= 0 ? '+' : ''}${L.t('ortak.yuzde', {'n': L.sayi(d, 1)})}';

/// Sapmayı 0-1 aralığında konuma çevirir; beş bölge eşit genişliktedir.
double konumOrani(double sapma) {
  double lin(double x, double a, double b, double c, double d) =>
      c + (x - a) / (b - a) * (d - c);
  if (sapma < -0.30) return 0.0;
  if (sapma < -0.15) return lin(sapma, -0.30, -0.15, 0.0, 0.2);
  if (sapma < -0.05) return lin(sapma, -0.15, -0.05, 0.2, 0.4);
  if (sapma <= 0.05) return lin(sapma, -0.05, 0.05, 0.4, 0.6);
  if (sapma <= 0.15) return lin(sapma, 0.05, 0.15, 0.6, 0.8);
  if (sapma <= 0.30) return lin(sapma, 0.15, 0.30, 0.8, 1.0);
  return 1.0;
}

/// Beş bölgeli skala ve ilanın yeri.
class KonumSkalasi extends StatelessWidget {
  const KonumSkalasi(this.sapma, {super.key});
  final double sapma;

  @override
  Widget build(BuildContext context) {
    const renkler = [
      Color(0xFFE8EEF7), Color(0xFFC9D8EE), Color(0xFFA9BEDD),
      Color(0xFFF4C2CB), Color(0xFFC8102E),
    ];
    return LayoutBuilder(builder: (context, c) {
      final x = konumOrani(sapma) * c.maxWidth;
      return SizedBox(
        height: 34,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            top: 14, left: 0, right: 0, height: 10,
            child: Row(children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                    child: Container(
                  margin: EdgeInsets.only(right: i == 4 ? 0 : 2),
                  decoration: BoxDecoration(
                    color: renkler[i],
                    borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(i == 0 ? 6 : 1),
                        right: Radius.circular(i == 4 ? 6 : 1)),
                  ),
                )),
            ]),
          ),
          Positioned(
            left: x - 8, top: 0,
            child: const Icon(Icons.arrow_drop_down, size: 22, color: Renk.lacivert),
          ),
          Positioned(
            left: x - 1.5, top: 12, width: 3, height: 14,
            child: Container(color: Renk.lacivert),
          ),
        ]),
      );
    });
  }
}

/// Mülk ekranındaki "Fiyat konumu" kartı.
class FiyatKonumKarti extends StatelessWidget {
  const FiyatKonumKarti({super.key, required this.mulk});
  final Mulk mulk;

  @override
  Widget build(BuildContext context) {
    final havuz = context.watch<AppState>().mulkler;
    return FutureBuilder<KfeVeri>(
      future: kfeYukle(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final k = hesapla(mulk, havuz, snap.data!);
        return Kart(
          margin: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(L.t('fiyat_konum.fiyat_konumu'),
                      style: TextStyle(fontFamily: Yazi.serif, fontWeight: FontWeight.w700, fontSize: 17, color: Renk.lacivert))),
              if (k.seviye != null)
                Hap(seviyeAdi(k.seviye!),
                    ton: (k.seviye == KonumSeviye.civar)
                        ? HapTonu.lacivert
                        : (k.seviye == KonumSeviye.dusuk || k.seviye == KonumSeviye.yuksek)
                            ? HapTonu.kirmizi
                            : HapTonu.notr),
            ]),
            const SizedBox(height: 8),
            if (k.seviye == null)
              Text(k.neden ?? '', style: const TextStyle(color: Renk.soluk, fontSize: 13, height: 1.4))
            else ...[
              Text(
                  '${_yuzde(k.sapma!.abs() * 100, isaret: false)} ' +
                  L.t(k.sapma! >= 0 ? 'fiyat_konum.ustunde' : 'fiyat_konum.altinda'),
                  style: Yazi.fiyat.copyWith(fontSize: 26)),
              const SizedBox(height: 4),
              KonumSkalasi(k.sapma!),
              const SizedBox(height: 4),
              Text(
                  L.t('fiyat_konum.ilan_emsal', {'ilan': tl(k.ilanBirim!), 'medyan': tl(k.medyanBirim!), 'n': k.emsalSayisi}),
                  style: const TextStyle(fontSize: 13, height: 1.4)),
              if (k.sapma!.abs() > 0.5) ...[
                const SizedBox(height: 4),
                Text(L.t('fiyat_konum.fark_cok_buyuk_ilanin_fiyatini'),
                    style: TextStyle(color: Renk.kirmizi, fontSize: 12, height: 1.4)),
              ],
              const SizedBox(height: 4),
              Text(
                  k.endeksliDuzeltme
                      ? L.t('fiyat_konum.endeksle_tasindi', {'bolge': k.bolgeAdi})
                      : L.t('fiyat_konum.bu_turde_tcmb_endeksi_uygulanmaz'),
                  style: const TextStyle(color: Renk.soluk, fontSize: 12, height: 1.4)),
            ],
            if (k.bolgeYillik != null) ...[
              const Divider(height: 22),
              Text(
                  L.t('fiyat_konum.bolge_yillik', {'bolge': k.bolgeBulundu ? k.bolgeAdi : L.t('fiyat_konum.turkiye_geneli'), 'deger': _yuzde(k.bolgeYillik!)}) +
                  (k.bolgeBulundu && k.turkiyeYillik != null ? L.t('fiyat_konum.turkiye_deger', {'deger': _yuzde(k.turkiyeYillik!)}) : ''),
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ],
            const SizedBox(height: 6),
            Text(
                L.t('fiyat_konum.kaynak_tcmb_kfe_nominal_tl'),
                style: TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4)),
          ]),
        );
      },
    );
  }
}
