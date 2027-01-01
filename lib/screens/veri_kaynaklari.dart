import '../l10n.dart';
import '../theme.dart';
import 'package:flutter/material.dart';

/// Kullanılan veri ve harita kaynaklarının atıfları (lisans gereği görünür olmalı).
List<MapEntry<String, String>> get kVeriKaynaklari => [
  MapEntry(L.t('veri.harita'), L.t('veri.osm_katki')),
  MapEntry(L.t('cevre.baslik'), '© OpenStreetMap contributors (ODbL 1.0); Overture Maps Foundation, Foursquare, AllThePlaces (CDLA-Permissive-2.0, Apache-2.0, CC0-1.0)'),
  // Copernicus lisansı bu iki cümlenin aynen yazılmasını ister.
  MapEntry(L.t('karne.arazi'), 'produced using Copernicus WorldDEM-30 and WorldDEM-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30 and WorldDEM-90.'),
  MapEntry(L.t('karne.manzara'), 'GHS-BUILT-H R2023A © European Union, European Commission Joint Research Centre (CC BY 4.0), processed'),
  MapEntry(L.t('veri.uydu'), 'Esri, Vantor, GeoEye, Earthstar Geographics, CNES/Airbus DS, USDA, USGS, AeroGRID, IGN, GIS User Community'),
  MapEntry(L.t('veri.ilce_sinirlari'), '© OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0)'),
  MapEntry(L.t('veri.adlar'), L.t('veri.adlar_kaynak')),
  MapEntry(L.t('veri.fotograflar'), L.t('veri.unsplash')),
  MapEntry(L.t('veri.yazi_tipi'), 'Great Vibes, SIL Open Font License 1.1'),
  MapEntry(L.t('veri.harita_altyapisi'), 'flutter_map (BSD-3-Clause)'),
  MapEntry(L.t('veri.konut_fiyatlari'), L.t('veri.tcmb')),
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
