import 'package:flutter/material.dart';

/// Kullanılan veri ve harita kaynaklarının atıfları (lisans gereği görünür olmalı).
const List<MapEntry<String, String>> kVeriKaynaklari = [
  MapEntry('Harita', '© OpenStreetMap katkıda bulunanlar (ODbL 1.0) · openstreetmap.org/copyright'),
  MapEntry('Uydu görüntüsü', 'Esri, Maxar, Earthstar Geographics'),
  MapEntry('İlçe sınırları', '© OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0)'),
  MapEntry('İl, ilçe ve mahalle adları', 'T.C. İçişleri Bakanlığı Nüfus ve Vatandaşlık İşleri Genel Müdürlüğü adres kayıt sistemi (adres.nvi.gov.tr). Derlenmiş veri seti: github.com/melihozkara/il-ilce-mahalle-sokak-veritabani (yazarı verinin kullanılmasına izin vermektedir)'),
  MapEntry('Fotoğraflar', 'Unsplash Lisansı: Tobias Wilden, Ibrahim Uzun, Jakub Żerdzicki, Lucas Kepner (unsplash.com)'),
  MapEntry('Yazı tipi', 'Great Vibes, SIL Open Font License 1.1'),
  MapEntry('Harita altyapısı', 'flutter_map (BSD-3-Clause)'),
  MapEntry('Konut fiyatları ve kredi faizi',
      'TCMB EVDS (Elektronik Veri Dağıtım Sistemi). TCMB yalnızca veri sağlayıcıdır; '
          'yorum ve hesap uygulamaya aittir.'),
];

const String kYasalUyari =
    'Bu uygulama yatırım danışmanlığı ya da ekspertiz hizmeti değildir. Tahminler ve '
    'hesaplar bilgi amaçlıdır; resmi işlemlerde güncel mevzuat ve uzman görüşü esas alınmalıdır.';

Future<void> veriKaynaklariGoster(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Veri kaynakları ve atıflar'),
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
            Text(kYasalUyari, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
    ),
  );
}
