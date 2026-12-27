import '../l10n.dart';
import '../theme.dart';
import '../ulke.dart';
import 'package:flutter/material.dart';

/// Kullanılan veri ve harita kaynaklarının atıfları (lisans gereği görünür olmalı).
List<MapEntry<String, String>> get kVeriKaynaklari => [
  MapEntry(L.t('veri.harita'), L.t('veri.osm_katki')),
  MapEntry(L.t('veri.uydu'), 'Esri, Vantor, GeoEye, Earthstar Geographics, CNES/Airbus DS, USDA, USGS, AeroGRID, IGN, GIS User Community'),
  MapEntry(L.t('veri.ilce_sinirlari'), L.t('veri.ilce_sinirlari_kaynak')),
  MapEntry(L.t('veri.adlar'), L.t('veri.adlar_kaynak')),
  MapEntry(L.t('veri.fotograflar'), L.t('veri.unsplash')),
  MapEntry(L.t('veri.yazi_tipi'), 'Great Vibes, SIL Open Font License 1.1'),
  MapEntry(L.t('veri.harita_altyapisi'), 'flutter_map (BSD-3-Clause)'),
  MapEntry(L.t('veri.konut_fiyatlari'), L.t('veri.tcmb')),
  if (Ulke.ispanya) ...[
    MapEntry(L.t('suc.baslik'), L.t('suc.atif')),
    MapEntry(L.t('ulke.kira_faiz'), L.t('ulke.kira_faiz_kaynak')),
  ],
];

String get kYasalUyari => L.t('veri.yasal_uyari');

Future<void> veriKaynaklariGoster(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(L.t('veri.baslik')),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in kVeriKaynaklari) ...[
              Text(k.key, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(k.value),
              const SizedBox(height: 12),
            ],
            Text(kYasalUyari, style: TextStyle(fontSize: 12.5, color: Renk.soluk)),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('veri.kapat')))],
    ),
  );
}
