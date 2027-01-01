import 'dart:async';

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../screens/paywall.dart';
import '../pro_sorusu.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../l10n.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'eslesme_gosterisi.dart';
import 'tel_esitleyici.dart';
import 'tel_istemci.dart';

/// Ayarlar › Eşleştir: bilgisayardaki karekodu taratır, eşleşme ve eşitleme durumunu gösterir.
class EslestirEkrani extends StatefulWidget {
  const EslestirEkrani({super.key, this.kod});

  /// Telefonun kamerasından okutulan karekod; doluysa tarayıcı açılmadan bilgisayara bağlanılır.
  final String? kod;

  static _EslestirEkraniState? _acik;
  static bool get acikMi => _acik?.mounted ?? false;

  /// Sayfa zaten açıksa kodu ona verir (üst üste ikinci sayfa açılmaz).
  static bool acikOlanaVer(String kod) {
    final a = _acik;
    if (a == null || !a.mounted) return false;
    Navigator.of(a.context).popUntil((r) => r == ModalRoute.of(a.context) || r.isFirst);
    unawaited(a._baglan(kod));
    return true;
  }

  @override
  State<EslestirEkrani> createState() => _EslestirEkraniState();
}

class _EslestirEkraniState extends State<EslestirEkrani> {
  String? _sonuc; // null | sifresiz | yetkisiz | ulasilamadi | eskidi | bekle | gecersiz | yetki_yok | reddedildi
  bool _bekliyor = false;
  int _deneme = 0;

  /// Telefonun kamerasıyla üst üste kaç kez bağlanılamadı; 3 olunca uygulama içi okuyucu önerilir.
  /// Her kamera denemesi sayfayı yeniden açabildiği için sayfadan bağımsız tutulur.
  static int _kamera = 0;

  /// Karekod okununca bilgisayardan gelen bilgiler; kullanıcı onaylayana kadar gösterilir.
  Map<String, String>? _pc;
  bool _pcBekleniyor = false;

  Future<void> _tarat() async {
    final kod = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _Tarayici()));
    if (kod == null || !mounted) return;
    _kamera = 0;
    await _baglan(kod, kamera: false);
  }

  @override
  void initState() {
    super.initState();
    EslestirEkrani._acik = this;
    if (widget.kod case final k?) {
      _bekliyor = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _baglan(k));
    }
  }

  /// Karekoddaki bilgisayara bağlanır; bilgileri onay için gösterir.
  Future<void> _baglan(String kod, {bool kamera = true}) async {
    // Eşleşme tamamlanırken gelen ikinci kod yarıda kesmesin.
    if (!mounted || _pcBekleniyor) return;
    final no = ++_deneme;
    setState(() {
      _bekliyor = true;
      _sonuc = null;
      _pc = null;
    });
    final (hata, pc) = await TelIstemci.ornek.tanis(kod);
    if (!mounted || no != _deneme) return;
    setState(() {
      _bekliyor = false;
      _sonuc = hata;
      _pc = pc;
      if (hata == null) _kamera = 0;
      if (kamera && (hata == 'ulasilamadi' || hata == 'eskidi')) _kamera++;
    });
  }

  Future<void> _onayla() async {
    setState(() => _pcBekleniyor = true);
    final r = await TelIstemci.ornek.onayla();
    if (!mounted) return;
    setState(() {
      _pcBekleniyor = false;
      _pc = null;
      _sonuc = r;
    });
    if (r == null) {
      // Bilgisayarda da aynı anda "Eşleşme tamamlandı" gösterisi oynar.
      await eslesmeKutlamasi(context, ad: context.read<AppState>().adSoyad.trim());
      if (!mounted) return;
      // Bilgisayar Pro, telefon değilse: "telefonda da Pro ister misiniz?" Pro kendiliğinden taşınmaz.
      await eslesmeProSorusu(context,
          buCihazPro: context.read<AppState>().isPro,
          karsiPro: TelIstemci.ornek.pcPro,
          soru: L.t('pro.pc_pro_soru'),
          evet: () => showPaywall(context));
    }
  }

  Future<void> _vazgec() async {
    setState(() => _pc = null);
    await TelIstemci.ornek.vazgec();
  }

  @override
  void dispose() {
    if (EslestirEkrani._acik == this) EslestirEkrani._acik = null;
    if (_pc != null && !_pcBekleniyor) unawaited(TelIstemci.ornek.vazgec());
    super.dispose();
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
          if (_pc != null) ...[
            Kart(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.desktop_windows_outlined, size: 40, color: Renk.lacivertOrta),
                  const SizedBox(height: 6),
                  Text(
                    L.t('tel.pc_eslestiriliyor'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const Divider(height: 24),
                  for (final (k, v) in [
                    ('tel.l_bilgisayar', _pc!['ad']!),
                    ('tel.l_kisi', _pc!['kisi']!),
                    ('tel.l_ofis', _pc!['ofis']!),
                    ('tel.l_yetki', L.t('tel.yetki_eslesiyor', {'no': _pc!['yetki']!})),
                    ('tel.l_ag', _pc!['ag']!),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 104, child: Text(L.t(k), style: TextStyle(color: Renk.soluk))),
                          Expanded(
                            child: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    _pcBekleniyor ? L.t('tel.pc_onay_bekleniyor') : L.t('tel.iki_taraf_onay'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Renk.soluk, height: 1.4),
                  ),
                  if (_pcBekleniyor) ...[
                    const SizedBox(height: 16),
                    Center(child: EslesmeGosterisi(tamam: false, boyut: 120, baslik: L.t('tel.g_taraniyor'))),
                  ],
                ],
              ),
            ),
            if (!_pcBekleniyor)
              Row(
                children: [
                  Expanded(child: OutlinedButton(onPressed: _vazgec, child: Text(L.t('tel.vazgec')))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: _onayla, child: Text(L.t('tel.eslestir_dugme')))),
                ],
              ),
          ] else if (_bekliyor) ...[
            const SizedBox(height: 40),
            Center(child: EslesmeGosterisi(tamam: false, boyut: 170, baslik: L.t('tel.g_taraniyor'), alt: L.t('tel.baglaniyor'))),
          ] else if (_sonuc == 'yetkisiz' || (t.durum == 'yetkisiz' && _sonuc == null)) ...[
            uyari(
              Icons.block_rounded,
              L.t('tel.yetkisiz'),
              t.farkliAlanlar.isEmpty
                  ? L.t('tel.yetkisiz_metin')
                  : L.t('tel.farkli_metin', {'alanlar': t.farkliAlanlar.map((a) => L.t(const {'ad': 'profile.ad_soyad', 'ofis': 'profile.ofis_adi'}[a] ?? 'profile.telefon')).join(', ')}),
            ),
            FilledButton(onPressed: () => setState(() => _sonuc = 'tamam'), child: Text(L.t('tel.tamam'))),
          ] else if (_sonuc == 'ulasilamadi' ||
              _sonuc == 'gecersiz' ||
              _sonuc == 'eskidi' ||
              _sonuc == 'bekle' ||
              _sonuc == 'sifresiz' ||
              ((t.yenilenmeli || t.durum == 'taninmiyor') && _sonuc == null) ||
              _sonuc == 'yetki_yok' ||
              _sonuc == 'reddedildi') ...[
            uyari(
              _sonuc == null ? Icons.lock_outline_rounded : Icons.wifi_off_rounded,
              _sonuc == null ? L.t('tel.yenile_baslik') : L.t('tel.olmadi'),
              L.t(switch (_sonuc) {
                null when !t.yenilenmeli => 'tel.taninmiyor',
                null || 'sifresiz' => 'tel.sifreli_yenile',
                'ulasilamadi' || 'eskidi' when _kamera >= 3 => 'tel.uc_deneme',
                'gecersiz' => 'tel.gecersiz',
                'eskidi' => 'tel.eskidi',
                'bekle' => 'tel.bekle',
                'yetki_yok' => 'tel.yetki_gir',
                'reddedildi' => 'tel.pc_reddetti',
                _ => 'tel.ulasilamadi',
              }, {'dk': t.bekleDk}),
            ),
            FilledButton(onPressed: _tarat, child: Text(L.t(_kamera >= 3 ? 'tel.tarat' : 'tel.tekrar_tarat'))),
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
                              : t.durum == 'yetkisiz'
                              ? L.t('tel.yetkisiz')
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
            const SizedBox(height: 16),
            Text(
              L.t('tel.kamera_acmazsa'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Renk.soluk, fontSize: 13, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

/// Uygulama içi okuyucunun gördüğü karekodlardan eşleştirme karekodu; yoksa null. Hem web adresi biçimini hem
/// eskisini okur ve siteye hiç bağlanmaz. Kalıcı yoldur: site erişilemezken kameradan açılmayan karekod
/// buradan okutulur, kaldırılmamalı.
@visibleForTesting
String? eslesmeKodu(Iterable<String?> okunan) =>
    okunan.whereType<String>().where((k) => TelSabit.coz(k) != null).firstOrNull;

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
              final kod = eslesmeKodu(c.barcodes.map((b) => b.rawValue));
              if (_bitti || kod == null) return;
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
