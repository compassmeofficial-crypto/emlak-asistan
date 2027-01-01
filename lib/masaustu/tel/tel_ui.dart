import 'dart:async';

import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app_state.dart';
import '../../l10n.dart';
import '../ag/ag_motor.dart';
import '../giris.dart';
import '../ortak.dart';
import 'eslesme_gosterisi.dart';
import 'eslesme_anahtari.dart';
import 'tel_sunucu.dart';

/// Karekodu çizer.
class Karekod extends StatelessWidget {
  const Karekod(this.veri, {super.key, this.boyut = 78});
  final String veri;
  final double boyut;
  @override
  Widget build(BuildContext context) => Container(
    width: boyut,
    height: boyut,
    // Okunabilmesi için kodun çevresinde beyaz boşluk (sessiz bölge) gerekir.
    padding: EdgeInsets.all(boyut * 0.07),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
    child: CustomPaint(painter: _KarekodBoya(veri)),
  );
}

class _KarekodBoya extends CustomPainter {
  _KarekodBoya(this.veri);
  final String veri;
  @override
  void paint(Canvas c, Size s) {
    final boya = Paint()..color = const Color(0xFF0B1F3A);
    for (final e in Barcode.qrCode().make(veri, width: s.width, height: s.height)) {
      if (e is BarcodeBar && e.black) c.drawRect(Rect.fromLTWH(e.left, e.top, e.width + 0.3, e.height + 0.3), boya);
    }
  }

  @override
  bool shouldRepaint(_KarekodBoya o) => o.veri != veri;
}

/// Menünün sol altındaki sabit eşleştirme karekodu.
class TelKarekodKarti extends StatelessWidget {
  const TelKarekodKarti({super.key});
  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final t = context.watch<TelSunucu>();
    final saat = t.sonEsitleme;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x73E9B94E)),
      ),
      child:
          !t.hazir || t.anahtar.isEmpty
              ? Row(
                children: [
                  const Icon(Icons.qr_code_2_rounded, color: MR.altin, size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      L.t('tel.qr_profil'),
                      style: const TextStyle(color: MR.ikincil, fontSize: 11.5, height: 1.35),
                    ),
                  ),
                ],
              )
              : InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _buyukGoster(context, t),
                child: Row(
                children: [
                  // Telefonun kendi kamerasının açtığı karekod; 1.0.17 ve sonrası uygulama içinden de okur.
                  // 1.0.14 ve öncesi için büyük pencerede "Uygulama içinden" seçeneği var.
                  Karekod(t.karekod),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          L.t('tel.qr_baslik'),
                          maxLines: 2,
                          style: const TextStyle(color: MR.altinAcik, fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          L.t('tel.qr_s_kamera'),
                          style: const TextStyle(color: MR.ikincil, fontSize: 11.5, height: 1.35),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          L.t('tel.qr_buyut'),
                          style: const TextStyle(color: MR.altin, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                        if (saat != null) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: MR.yesil),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  L.t('tel.esitlendi_saat', {'saat': DateFormat.Hm(L.intlYerel).format(saat)}),
                                  style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              ),
    );
  }

  /// Menüdeki küçük kod telefonla zor okunur; tıklayınca büyük hâli açılır.
  /// Önce kamera karekodu durur: kullanıcı ekranda gördüğü kodu kendiliğinden telefonun kamerasıyla okutuyor.
  /// "Uygulama içinden" seçeneği kaldırılmaz: eski telefon sürümleri ve kameranın açamadığı telefonlar içindir.
  static void _buyukGoster(BuildContext context, TelSunucu t) {
    var uygulamadan = false;
    showDialog<void>(
      context: context,
      builder:
          (c) => StatefulBuilder(
            builder:
                (c, yenile) => AlertDialog(
                  title: Text(L.t('tel.qr_baslik'), textAlign: TextAlign.center),
                  content: SizedBox(
                    width: 380,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: false,
                                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                                label: Text(L.t('tel.qr_s_kamera'), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                              ButtonSegment(
                                value: true,
                                icon: const Icon(Icons.phone_android_rounded, size: 18),
                                label: Text(L.t('tel.qr_s_uygulama'), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ],
                            selected: {uygulamadan},
                            onSelectionChanged: (v) => yenile(() => uygulamadan = v.first),
                          ),
                          const SizedBox(height: 16),
                          // Anahtar yenilenince açık pencere de yeni karekodu gösterir.
                          ListenableBuilder(
                            listenable: t,
                            builder: (_, _) => Karekod(uygulamadan ? t.eskiKarekod : t.karekod, boyut: 340),
                          ),
                          const SizedBox(height: 14),
                          Text(L.t(uygulamadan ? 'tel.qr_alt' : 'tel.qr_kamera'), textAlign: TextAlign.center),
                          if (!uygulamadan) ...[
                            const SizedBox(height: 8),
                            // Site kapalıysa kamera uygulamayı açamaz; uygulama içinden okutma siteye bağlı değil.
                            Text(
                              L.t('tel.qr_kamera_not'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: MR.ikincil, fontSize: 12.5, height: 1.4),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(L.t('veri.kapat')))],
                ),
          ),
    );
  }
}

/// Yanlış bilgiyle eşleşme denenince sol altta kalan uyarı; kapatılana kadar durur.
class TelYanlisUyarisi extends StatelessWidget {
  const TelYanlisUyarisi({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<YanlisDeneme?>(
      valueListenable: TelSunucu.ornek.yanlisDeneme,
      builder: (context, y, _) {
        if (y == null) return const SizedBox.shrink();
        return Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 6, 14),
          decoration: BoxDecoration(
            color: const Color(0xFF3A1620),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x99F87171)),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 12))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Icon(Icons.gpp_maybe_outlined, color: Color(0xFFFCA5A5), size: 24),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      L.t('tel.yanlis_baslik'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      L.t('tel.yanlis_metin', {'telefon': y.telefon.isEmpty ? y.ip : y.telefon}),
                      style: const TextStyle(color: Color(0xFFF3D3D7), fontSize: 12.5, height: 1.4),
                    ),
                    if (y.durdu) ...[
                      const SizedBox(height: 6),
                      Text(
                        L.t('tel.yanlis_durdu', {'dk': DenemeSiniri.bekleme.inMinutes}),
                        style: const TextStyle(color: Color(0xFFFFD28A), fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: L.t('veri.kapat'),
                onPressed: () => TelSunucu.ornek.yanlisDeneme.value = null,
                icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFF3D3D7)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Eşitleme bitince sol altta birkaç saniyelik bildirim.
class TelBildirimi extends StatefulWidget {
  const TelBildirimi({super.key});
  @override
  State<TelBildirimi> createState() => _TelBildirimiState();
}

class _TelBildirimiState extends State<TelBildirimi> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    TelSunucu.ornek.bildirim.addListener(_geldi);
  }

  void _geldi() {
    _t?.cancel();
    if (TelSunucu.ornek.bildirim.value != null) {
      _t = Timer(const Duration(seconds: 6), () => TelSunucu.ornek.bildirim.value = null);
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    TelSunucu.ornek.bildirim.removeListener(_geldi);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<(int, int)?>(
      valueListenable: TelSunucu.ornek.bildirim,
      builder: (context, b, _) {
        if (b == null) return const SizedBox.shrink();
        return Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF13284A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x8034D399)),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 12))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x3334D399)),
                child: const Icon(Icons.check_rounded, color: Color(0xFF6EE7B7), size: 18),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      L.t('tel.toast_baslik'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      L.t('tel.toast_metin', {'g': b.$1, 'v': b.$2}),
                      style: const TextStyle(color: MR.ikincil, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Yetkisiz eşleşme denemesinde açılan kilit: şifre girilince kaldığın yerden devam edersin.
class TelKilitEkrani extends StatefulWidget {
  const TelKilitEkrani({super.key, required this.zaman, required this.onAcildi, this.metin});
  final DateTime zaman;
  final VoidCallback onAcildi;

  /// Verilirse yetkisiz deneme yazısı yerine bu gösterilir (otomatik kilitte).
  final String? metin;
  @override
  State<TelKilitEkrani> createState() => _TelKilitEkraniState();
}

class _TelKilitEkraniState extends State<TelKilitEkrani> {
  final _sifre = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    _sifre.dispose();
    super.dispose();
  }

  void _dene() {
    final s = context.read<AppState>();
    final m = AgMotor.ornek;
    final dogru = m.bagliMod ? m.yerelSifreDogru(_sifre.text) : Giris.sifreDogru(s, _sifre.text);
    if (dogru) {
      widget.onAcildi();
    } else {
      _sifre.clear();
      setState(() => _hata = L.t('tel.sifre_yanlis'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GirisZemin(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          girisUst(
            L.t('tel.kilit_baslik'),
            widget.metin ?? L.t('tel.kilit_metin', {'saat': DateFormat.Hm(L.intlYerel).format(widget.zaman)}),
          ),
          SifreAlani(c: _sifre, etiket: L.t('giris.sifre'), autofocus: true, onSubmitted: (_) => _dene()),
          if (_hata != null) ...[
            const SizedBox(height: 10),
            Text(_hata!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 18),
          girisDugme(L.t('tel.kilit_ac'), _dene),
        ],
      ),
    );
  }
}

/// Bilgisayardaki eşleşme penceresi: telefonun bilgileri, "Eşleştir / Vazgeç".
class TelEslesmePenceresi extends StatefulWidget {
  const TelEslesmePenceresi({super.key, required this.talep});
  final EslesmeTalebi talep;
  @override
  State<TelEslesmePenceresi> createState() => _TelEslesmePenceresiState();
}

class _TelEslesmePenceresiState extends State<TelEslesmePenceresi> {
  @override
  void initState() {
    super.initState();
    widget.talep.durum.addListener(_degisti);
  }

  @override
  void dispose() {
    widget.talep.durum.removeListener(_degisti);
    super.dispose();
  }

  void _degisti() {
    if (!mounted) return;
    setState(() {});
    if (widget.talep.durum.value == 'eslesti') {
      // Kutlama tam ekran oynar (telefonda da aynı anda).
      Navigator.of(context).pop();
    } else if (widget.talep.bitti) {
      Timer(const Duration(seconds: 3), () {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.talep;
    final d = t.durum.value;
    Widget satir(String etiket, String deger) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(etiket, style: const TextStyle(color: MR.soluk, fontSize: 13))),
          Expanded(child: Text(deger.isEmpty ? '—' : deger, style: const TextStyle(color: Colors.white, fontSize: 13.5))),
        ],
      ),
    );
    final (renk, metin) = switch (d) {
      'eslesti' => (MR.yesil, L.t('tel.eslesti_ok')),
      'reddedildi' => (MR.kirmizi, L.t('tel.reddettiniz')),
      'iptal' => (MR.kirmizi, L.t('tel.tel_vazgecti')),
      'pc_onay' => (MR.altin, L.t('tel.tel_onay_bekleniyor')),
      'tel_onay' => (MR.altin, L.t('tel.tel_onayladi')),
      _ => (MR.altin, L.t('tel.iki_taraf_onay')),
    };
    final bekliyor = d == 'bekliyor' || d == 'tel_onay';
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.phone_android_rounded, color: MR.altin),
          const SizedBox(width: 10),
          Expanded(child: Text(L.t('tel.tel_eslestiriliyor'))),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!t.bitti) ...[
              Center(child: EslesmeGosterisi(tamam: false, boyut: 130, baslik: L.t('tel.g_taraniyor'))),
              const SizedBox(height: 14),
            ],
            satir(L.t('tel.l_kisi'), t.kisi),
            satir(L.t('tel.l_ofis'), t.ofis),
            satir(L.t('tel.l_telefon'), t.telefon),
            satir(L.t('tel.l_yetki'), L.t('tel.yetki_eslesiyor', {'no': t.yetki4})),
            satir(L.t('tel.l_ag'), t.ip),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: renk.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: renk.withValues(alpha: 0.5)),
              ),
              child: Text(metin, style: TextStyle(color: renk, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
      actions: [
        if (bekliyor) ...[
          TextButton(onPressed: () => t.bilgisayarKarari(false), child: Text(L.t('tel.vazgec'))),
          FilledButton(onPressed: () => t.bilgisayarKarari(true), child: Text(L.t('tel.eslestir_dugme'))),
        ] else if (t.bitti)
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(L.t('veri.kapat'))),
      ],
    );
  }
}
