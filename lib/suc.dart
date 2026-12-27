import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'ilce_bul.dart';
import 'l10n.dart';
import 'theme.dart';

enum SucSeviye { dusuk, orta, yuksek }

const sucRenkleri = {
  SucSeviye.dusuk: Color(0xFF16A34A),
  SucSeviye.orta: Color(0xFFEAB308),
  SucSeviye.yuksek: Color(0xFFDC2626),
};

/// Bir bölgenin bin kişiye düşen yıllık suç sayısı.
class SucOrani {
  const SucOrani(this.ad, this.oran, this.ilMi);
  final String ad;
  final double oran;

  /// Belediyenin kendi verisi yoksa (20.000 altı) ilin ortalaması kullanılır.
  final bool ilMi;
}

/// İspanya İçişleri Bakanlığı'nın kayıtlı suçları ÷ INE nüfusu. Siber suçlar dahil değildir:
/// yerle ilgileri yoktur, mağdurun oturduğu yere yazılır.
class SucVeri {
  SucVeri._(this.donem, this.ulke, this._iller, this._belediyeler);
  final String donem;
  final double ulke;
  final Map<String, double> _iller;
  final Map<String, double> _belediyeler;

  static SucVeri coz(String metin) {
    final j = jsonDecode(metin) as Map<String, dynamic>;
    return SucVeri._(
      j['donem'] as String,
      (j['ulke'] as num).toDouble(),
      {for (final e in (j['iller'] as Map).entries) e.key as String: (e.value as num).toDouble()},
      {for (final e in (j['belediyeler'] as Map).entries) e.key as String: ((e.value as List).first as num).toDouble()},
    );
  }

  static Future<SucVeri>? _onbellek;
  static Future<SucVeri> yukle() =>
      _onbellek ??= rootBundle.loadString('assets/data/es/suc.json').then(coz);

  double? il(String ad) => _iller[ad];

  SucOrani? bul(IlceYeri y) {
    final b = _belediyeler['${y.il}|${y.ilce}'];
    if (b != null) return SucOrani(y.ilce!, b, false);
    final i = _iller[y.il];
    return i == null ? null : SucOrani(y.il, i, true);
  }

  /// Ülke ortalamasının %20'den fazla üstü kırmızı, %20'den fazla altı yeşil, arası sarı.
  SucSeviye seviye(double oran) => oran > ulke * 1.2
      ? SucSeviye.yuksek
      : (oran < ulke * 0.8 ? SucSeviye.dusuk : SucSeviye.orta);

  Color renk(double oran) => sucRenkleri[seviye(oran)]!;
}

/// Dokunulan yerin suç oranı kartı.
class SucKarti extends StatelessWidget {
  const SucKarti({super.key, required this.konum});
  final IlceYeri konum;

  @override
  Widget build(BuildContext context) => FutureBuilder<SucVeri>(
        future: SucVeri.yukle(),
        builder: (context, snap) {
          final v = snap.data;
          final s = v?.bul(konum);
          if (v == null || s == null) return const SizedBox.shrink();
          final sv = v.seviye(s.oran), r = sucRenkleri[sv]!;
          return Card(
            key: const ValueKey('suc-karti'),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(L.t('suc.baslik'), style: Yazi.baslik.copyWith(fontSize: 18))),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: r, borderRadius: BorderRadius.circular(14)),
                    child: Text(L.t('suc.${sv.name}'),
                        style: TextStyle(
                            color: sv == SucSeviye.orta ? const Color(0xFF0B1F3A) : Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(L.t('suc.oran', {'n': L.sayi(s.oran, 1)}),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Renk.lacivert)),
                const SizedBox(height: 2),
                Text(L.t(s.ilMi ? 'suc.il' : 'suc.belediye',
                        {'ad': s.ad, 'donem': v.donem, 'ulke': L.sayi(v.ulke, 1)}),
                    style: const TextStyle(fontSize: 13, height: 1.4)),
                const SizedBox(height: 6),
                Text(L.t('suc.not'), style: TextStyle(color: Renk.soluk, fontSize: 11.5, height: 1.4)),
                const SizedBox(height: 4),
                Text(L.t('suc.kaynak', {'donem': v.donem}),
                    style: TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4)),
              ]),
            ),
          );
        },
      );
}

/// Haritanın üstündeki renk açıklaması.
class SucAciklamasi extends StatelessWidget {
  const SucAciklamasi({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: Renk.yuzey.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(12)),
        child: Wrap(spacing: 10, runSpacing: 2, children: [
          for (final e in sucRenkleri.entries)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: e.value, shape: BoxShape.circle)),
              const SizedBox(width: 4),
              Text(L.t('suc.${e.key.name}'), style: TextStyle(fontSize: 11, color: Renk.lacivert)),
            ]),
        ]),
      );
}
