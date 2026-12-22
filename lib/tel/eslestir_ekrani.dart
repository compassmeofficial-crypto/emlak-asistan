import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'tel_istemci.dart';

/// Ayarlar › Eşleştir: bilgisayardaki karekodu taratır, eşleşme ve eşitleme durumunu gösterir.
class EslestirEkrani extends StatefulWidget {
  const EslestirEkrani({super.key});
  @override
  State<EslestirEkrani> createState() => _EslestirEkraniState();
}

class _EslestirEkraniState extends State<EslestirEkrani> {
  String? _sonuc; // null | yetkisiz | ulasilamadi | gecersiz | yetki_yok
  bool _bekliyor = false;

  Future<void> _tarat() async {
    final kod = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _Tarayici()));
    if (kod == null || !mounted) return;
    setState(() {
      _bekliyor = true;
      _sonuc = null;
    });
    final r = await TelIstemci.ornek.eslestir(kod);
    if (!mounted) return;
    setState(() {
      _bekliyor = false;
      _sonuc = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TelIstemci>();
    final saat = t.sonEsitleme;
    Widget uyari(IconData ikon, String baslik, String metin) => Kart(
      color: Renk.kirmiziAcik,
      child: Column(
        children: [
          Icon(ikon, color: Renk.kirmizi, size: 44),
          const SizedBox(height: 8),
          Text(baslik, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Renk.kirmizi)),
          const SizedBox(height: 6),
          Text(metin, textAlign: TextAlign.center, style: const TextStyle(height: 1.4)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(L.t('tel.eslestir'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_bekliyor) ...[
            const SizedBox(height: 40),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            Center(child: Text(L.t('tel.baglaniyor'))),
          ] else if (_sonuc == 'yetkisiz' || (t.durum == 'yetkisiz' && _sonuc == null)) ...[
            uyari(Icons.block_rounded, L.t('tel.yetkisiz'), L.t('tel.yetkisiz_metin')),
            FilledButton(onPressed: () => setState(() => _sonuc = 'tamam'), child: Text(L.t('tel.tamam'))),
          ] else if (_sonuc == 'ulasilamadi' || _sonuc == 'gecersiz' || _sonuc == 'yetki_yok') ...[
            uyari(
              Icons.wifi_off_rounded,
              L.t('tel.olmadi'),
              L.t(switch (_sonuc) {
                'gecersiz' => 'tel.gecersiz',
                'yetki_yok' => 'tel.yetki_gir',
                _ => 'tel.ulasilamadi',
              }),
            ),
            FilledButton(onPressed: _tarat, child: Text(L.t('tel.tekrar_tarat'))),
          ] else if (t.eslesti) ...[
            Kart(
              child: Row(
                children: [
                  Icon(Icons.circle, size: 12, color: t.durum == 'bagli' ? Colors.green : Colors.orange),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.pcAd, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(
                          t.esitleniyor
                              ? L.t('tel.esitleniyor')
                              : t.durum == 'bagli'
                              ? L.t('tel.bagli', {'saat': saat == null ? '—' : fmtDateTime(saat)})
                              : L.t('tel.bekliyor', {'n': t.bekleyen}),
                          style: TextStyle(color: Renk.soluk, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (t.esitleniyor)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
            ),
            Text(L.t('tel.aciklama'), style: TextStyle(color: Renk.soluk, fontSize: 13, height: 1.4)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: t.esitleniyor ? null : t.esitle,
                    child: Text(L.t('tel.simdi_esitle')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Renk.kirmizi),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder:
                            (c) => AlertDialog(
                              content: Text(L.t('tel.kaldir_onay')),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L.t('tel.vazgec'))),
                                FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('tel.kaldir'))),
                              ],
                            ),
                      );
                      if (ok == true) await t.kaldir();
                    },
                    child: Text(L.t('tel.kaldir')),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 24),
            Icon(Icons.qr_code_scanner_rounded, size: 72, color: Renk.lacivertOrta),
            const SizedBox(height: 12),
            Text(
              L.t('tel.baslik'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(L.t('tel.nasil'), textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk, height: 1.4)),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _tarat,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: Text(L.t('tel.tarat')),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tarayici extends StatefulWidget {
  const _Tarayici();
  @override
  State<_Tarayici> createState() => _TarayiciState();
}

class _TarayiciState extends State<_Tarayici> {
  final _kamera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _bitti = false;

  @override
  void dispose() {
    _kamera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(L.t('tel.eslestir')),
        actions: [IconButton(onPressed: _kamera.toggleTorch, icon: const Icon(Icons.flashlight_on_outlined))],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _kamera,
            onDetect: (c) {
              final kod = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (_bitti || kod == null || !kod.startsWith('compasspro://')) return;
              _bitti = true;
              Navigator.of(context).pop(kod);
            },
            errorBuilder:
                (context, e) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      L.t('tel.kamera_yok'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE9B94E), width: 4),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Text(
              L.t('tel.nasil'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
