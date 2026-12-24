import 'ag/ag_motor.dart';
import 'ag/ofis_agi.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../bildirim.dart';
import '../disa_aktar.dart';
import '../foto.dart';
import '../l10n.dart';
import '../pro_kaynak.dart';
import '../main.dart' show kSurum;
import '../profil_resmi.dart';
import '../screens/dil_menusu.dart' show dilSec, DovizSecici;
import '../screens/paywall.dart';
import '../screens/profile_screen.dart';
import '../widgets.dart';
import 'ortak.dart';

/// Masaüstü profil: kişisel bilgiler, ayarlar ve modüller, abonelik, veri ve yedek.
class MProfil extends StatefulWidget {
  const MProfil({super.key});
  @override
  State<MProfil> createState() => _MProfilState();
}

class _MProfilState extends State<MProfil> {
  final _ad = TextEditingController();
  final _ofis = TextEditingController();
  final _tel = TextEditingController();
  final _yetki = TextEditingController();
  bool _yuklendi = false;
  Timer? _kayit;

  @override
  void dispose() {
    _kayit?.cancel();
    for (final c in [_ad, _ofis, _tel, _yetki]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Yazmayı bırakınca kendiliğinden kaydeder.
  void _degisti(AppState s, String anahtar, String deger) {
    _kayit?.cancel();
    _kayit = Timer(const Duration(milliseconds: 600), () => s.setAyar(anahtar, deger.trim()));
  }

  Future<void> _fotoSec(AppState s) async {
    final adlar = await FotoDeposu.sec(kamera: false, kalan: 1);
    if (adlar.isEmpty) return;
    final eski = s.ayar['profil_foto'] ?? '';
    await s.setAyar('profil_foto', adlar.first);
    if (eski.isNotEmpty) await FotoDeposu.sil(eski);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!_yuklendi) {
      _ad.text = s.adSoyad;
      _ofis.text = s.ofis;
      _tel.text = s.telefon;
      _yetki.text = s.yetkiNo;
      _yuklendi = true;
    }
    Widget alan(String etiket, TextEditingController c, String anahtar) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(etiket, style: const TextStyle(fontSize: 12.5, color: MR.soluk)),
          const SizedBox(height: 5),
          TextField(
            controller: c,
            style: const TextStyle(color: Colors.white),
            decoration: girisSusu(),
            onChanged: (v) => _degisti(s, anahtar, v),
          ),
        ],
      ),
    );
    Widget secim(String etiket, String deger, VoidCallback onTap) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(etiket, style: const TextStyle(fontSize: 12.5, color: MR.soluk)),
        const SizedBox(height: 5),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(deger, style: const TextStyle(color: Colors.white))),
                const Icon(Icons.expand_more_rounded, color: MR.soluk),
              ],
            ),
          ),
        ),
      ],
    );
    final foto = s.ayar['profil_foto'] ?? '';
    final sonYedek = s.sonYedek;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(
          L.t('profile.profil'),
          alt: L.t('masaustu.profil_alt'),
          sag: [
            CizgiDugme(L.t('ag.ofis_agi'), onTap: () => masaustuAc(context, const OfisAgiEkrani())),
            CizgiDugme(L.t('masaustu.tum_ayarlar'), onTap: () => masaustuAc(context, const ProfileScreen())),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(18),
                  child: ListView(
                    children: [
                      const SizedBox(height: 6),
                      Center(
                        child: GestureDetector(
                          onTap: FotoDeposu.destekli ? () => _fotoSec(s) : null,
                          child: ProfilResmi(ad: foto, boyut: 122, pro: s.isPro),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.adSoyad.isEmpty ? L.t('ana_kart.profil') : s.adSoyad,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'DejaVuSerif',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      if (s.ofis.isNotEmpty)
                        Text(
                          s.ofis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: MR.ikincil, fontSize: 13),
                        ),
                      const SizedBox(height: 10),
                      if (FotoDeposu.destekli)
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          children: [
                            CizgiDugme(L.t('profil.foto_sec'), yukseklik: 36, onTap: () => _fotoSec(s)),
                            if (foto.isNotEmpty)
                              CizgiDugme(
                                L.t('profil.foto_kaldir'),
                                yukseklik: 36,
                                onTap: () async {
                                  await s.setAyar('profil_foto', '');
                                  await FotoDeposu.sil(foto);
                                },
                              ),
                          ],
                        ),
                      const SizedBox(height: 18),
                      alan(L.t('profile.ad_soyad'), _ad, 'ad'),
                      alan(L.t('profile.ofis_adi'), _ofis, 'ofis'),
                      alan(L.t('profile.telefon'), _tel, 'telefon'),
                      alan(L.t('profile.yetki_no'), _yetki, 'yetki_no'),
                      SolukYazi(L.t('profile.pdf_sunumlarin_basliginda_gorunur'), boyut: 12),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(18),
                  child: ListView(
                    children: [
                      PanelBaslik(L.t('tab.ayarlar')),
                      Row(
                        children: [
                          Expanded(
                            child: secim(L.t('masaustu.uygulama_dili'), L.bilgi(L.kod).yerelAd, () => dilSec(context)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: PopupMenuButton<int>(
                              tooltip: '',
                              onSelected: s.setHatirlatmaDk,
                              itemBuilder:
                                  (_) => [
                                    for (final dk in Bildirimler.secenekler)
                                      CheckedPopupMenuItem(
                                        value: dk,
                                        checked: dk == s.hatirlatmaDk,
                                        child: Text(Bildirimler.etiket(dk)),
                                      ),
                                  ],
                              child: IgnorePointer(
                                child: secim(L.t('hatirlatici.baslik'), Bildirimler.etiket(s.hatirlatmaDk), () {}),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const DovizSecici(),
                      const SizedBox(height: 14),
                      Text(
                        L.t('modul.baslik').toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          letterSpacing: 1.4,
                          color: MR.altin,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final id in AppState.moduller)
                        Container(
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: MR.cizgi))),
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: s.modul(id),
                            activeThumbColor: MR.lacivert,
                            activeTrackColor: MR.altin,
                            onChanged: (v) => s.setModul(id, v),
                            title: Text(
                              L.t('modul.$id'),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            subtitle: Text(L.t('modul.${id}_a'), style: const TextStyle(color: MR.soluk, fontSize: 12)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1B2F55), Color(0xFF2A2A1F)],
                        ),
                        border: Border.all(color: const Color(0x80E9B94E)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'PRO',
                                style: TextStyle(
                                  fontFamily: 'DejaVuSerif',
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: MR.altin,
                                ),
                              ),
                              const SizedBox(width: 10),
                              s.isPro
                                  ? Rozet(L.t('masaustu.etkin'), const Color(0x2E34D399), const Color(0xFF6EE7B7))
                                  : Rozet(
                                    L.t('profile.ucretsiz_plan'),
                                    const Color(0x2E94A3B8),
                                    const Color(0xFFCBD5E1),
                                  ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            s.isPro
                                ? L.t('profile.tum_sinirlar_kaldirildi')
                                : L.t('profile.ucretsiz_limitler', {
                                  'm': AppState.freeMulkLimit,
                                  'c': AppState.freeMusteriLimit,
                                  'd': AppState.freeDegerleme,
                                }),
                            style: const TextStyle(color: MR.ikincil, fontSize: 13),
                          ),
                          if (ProKaynak.telefondan(s.ayar, DateTime.now())) ...[
                            const SizedBox(height: 6),
                            Text(L.t('pro.kaynak_telefon'), style: const TextStyle(color: MR.altin, fontSize: 12.5)),
                          ],
                          const SizedBox(height: 12),
                          if (!s.isPro) AltinDugme(L.t('profile.pro_ya_gec'), onTap: () => showPaywall(context)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: Panel(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PanelBaslik(
                              L.t('profile.veri_ve_yedek'),
                              sag: SolukYazi(L.t('masaustu.veriler_bilgisayarda')),
                            ),
                            if (AgMotor.ornek.yetkili('yedek'))
                              _VeriSatiri(
                                baslik: L.t('profile.yedek_al'),
                                alt: L.t('masaustu.yedek_al_alt'),
                                dugme: AltinDugme(
                                  L.t('profile.yedek_al'),
                                  yukseklik: 36,
                                  onTap: () => masaustuAc(context, const ProfileScreen(yedegeGit: true)),
                                ),
                              ),
                            if (AgMotor.ornek.yetkili('yedek'))
                              _VeriSatiri(
                                baslik: L.t('profile.yedekten_geri_yukle'),
                                alt: L.t('masaustu.geri_yukle_alt'),
                                dugme: CizgiDugme(
                                  L.t('masaustu.dosya_sec'),
                                  yukseklik: 36,
                                  onTap: () => masaustuAc(context, const ProfileScreen(yedegeGit: true)),
                                ),
                              ),
                            if (AgMotor.ornek.yetkili('disa_aktar'))
                              _VeriSatiri(
                                baslik: L.t('masaustu.excel_aktar'),
                                alt: L.t('masaustu.excel_alt'),
                                dugme: CizgiDugme(
                                  L.t('masaustu.aktar'),
                                  yukseklik: 36,
                                  onTap: () async {
                                    try {
                                      await DisaAktar.paylas(s);
                                    } catch (e) {
                                      if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
                                    }
                                  },
                                ),
                              ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0x1AE9B94E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x59E9B94E)),
                              ),
                              child: Text(
                                sonYedek == null
                                    ? L.t('masaustu.yedek_yok')
                                    : L.t('masaustu.son_yedek', {'t': fmtDateTime(sonYedek)}),
                                style: const TextStyle(color: MR.altinAcik, fontSize: 12.5),
                              ),
                            ),
                            const Spacer(),
                            SolukYazi(L.t('profile.derleme', {'surum': kSurum}), boyut: 11.5),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VeriSatiri extends StatelessWidget {
  const _VeriSatiri({required this.baslik, required this.alt, required this.dugme});
  final String baslik, alt;
  final Widget dugme;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(baslik, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              SolukYazi(alt, boyut: 12),
            ],
          ),
        ),
        const SizedBox(width: 10),
        dugme,
      ],
    ),
  );
}

