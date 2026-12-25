import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../../l10n.dart';
import '../../widgets.dart';
import '../ortak.dart';
import '../../tel/tel_sertifika.dart';
import 'ag_motor.dart';
import 'ag_ortak.dart';

/// Kişinin ajanda ve rozet rengi.
Color kisiRengi(String kullanici) => renkTek(kullanici);

/// Kaydı başka biri düzenlemiyorsa kilitleyip düzenleme ekranını açar.
Future<void> kilitliAc(BuildContext context, String tablo, int? id, Widget ekran) async {
  final m = AgMotor.ornek;
  if (id == null || !m.ofis) {
    await masaustuAc(context, ekran);
    return;
  }
  final sahip = await m.kilitAl(tablo, id);
  if (sahip != null) {
    if (context.mounted) snack(context, L.t('ag.duzenliyor', {'ad': sahip}));
    return;
  }
  final t = Timer.periodic(const Duration(minutes: 4), (_) => m.kilitAl(tablo, id));
  try {
    if (context.mounted) await masaustuAc(context, ekran);
  } finally {
    t.cancel();
    await m.kilitBirak(tablo, id);
  }
}

/// Başkası düzenliyorsa sarı uyarı şeridi.
class KilitSeridi extends StatelessWidget {
  const KilitSeridi({super.key, required this.tablo, required this.id});
  final String tablo;
  final int? id;
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    final ad = m.kilitSahibi(tablo, id);
    if (ad == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x1FF59E0B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x80F59E0B)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded, color: Color(0xFFFDE68A), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              L.t('ag.duzenliyor', {'ad': ad}),
              style: const TextStyle(color: Color(0xFFFDE68A), fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Üst çubuğun altındaki ofis satırı: çevrimiçi ve çevrimdışı kişiler.
class OfisSatiri extends StatelessWidget {
  const OfisSatiri({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (!m.ofis || m.kisiler.isEmpty) return const SizedBox.shrink();
    final l = [...m.kisiler]..sort((a, b) => (b.cevrimici ? 1 : 0) - (a.cevrimici ? 1 : 0));
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(top: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              L.t('ag.ofis').toUpperCase(),
              style: const TextStyle(fontSize: 11, letterSpacing: 1.4, color: MR.etiket, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 10),
            for (final k in l)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: k.cevrimici ? const Color(0x1A34D399) : Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: k.cevrimici ? const Color(0x5934D399) : const Color(0x1FFFFFFF)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: k.cevrimici ? MR.yesil : MR.etiket,
                          boxShadow: k.cevrimici ? const [BoxShadow(color: MR.yesil, blurRadius: 6)] : null,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        k.ad,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        k.cevrimici ? L.t('ag.cevrimici') : L.t('ag.cevrimdisi'),
                        style: TextStyle(fontSize: 12.5, color: k.cevrimici ? const Color(0xFF6EE7B7) : MR.soluk),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bağlı bilgisayarda ana bilgisayara ulaşılamıyorsa üstte şerit.
class CevrimdisiSeridi extends StatelessWidget {
  const CevrimdisiSeridi({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (m.hata == 'oturum') {
      return _serit(
        context,
        renk: const Color(0xFFFB7185),
        ikon: Icons.key_off_rounded,
        baslik: L.t('ag.oturum_dustu'),
        alt: L.t('ag.oturum_dustu_alt'),
        dugme: L.t('ag.yeniden_giris'),
        onTap: () => yenidenGirisPenceresi(context),
      );
    }
    if (m.ana && m.hata == 'port') {
      return _serit(
        context,
        renk: const Color(0xFFFB7185),
        ikon: Icons.error_outline_rounded,
        baslik: L.t('ag.port_hata'),
        alt: L.t('ag.port_hata_alt'),
      );
    }
    if (!m.bagliMod || m.bagli) return YedekUyarisi(motor: m);
    return _serit(
      context,
      renk: const Color(0xFFF59E0B),
      ikon: Icons.power_off_rounded,
      baslik: L.t('ag.cevrimdisi_baslik'),
      alt: m.bekleyen == 0 ? L.t('ag.cevrimdisi_alt0') : L.t('ag.cevrimdisi_alt', {'n': m.bekleyen}),
      yukleniyor: true,
    );
  }

  Widget _serit(
    BuildContext context, {
    required Color renk,
    required IconData ikon,
    required String baslik,
    required String alt,
    String? dugme,
    VoidCallback? onTap,
    bool yukleniyor = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: renk.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: renk.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(ikon, color: renk, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(baslik, style: TextStyle(color: Color.lerp(renk, Colors.white, 0.5), fontWeight: FontWeight.w800)),
                Text(alt, style: const TextStyle(color: Color(0xFFE8D9B0), fontSize: 12.5)),
              ],
            ),
          ),
          if (yukleniyor) ...[
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: renk)),
            const SizedBox(width: 8),
            Text(L.t('ag.araniyor'), style: TextStyle(color: renk, fontSize: 12.5)),
          ],
          if (dugme != null) CizgiDugme(dugme, onTap: onTap, yukseklik: 34),
        ],
      ),
    );
  }
}

/// Ana bilgisayarın kimliğini okur ve kullanıcıya iki ekrandaki güvenlik kodunu karşılaştırtır.
/// Onaylanan kimliği döner; kullanıcı vazgeçtiyse ''; bilgisayara ulaşılamadıysa null. Şifre bundan sonra gönderilir.
Future<String?> guvenlikKoduOnayi(BuildContext context, String adres) async {
  final iz = await TelSertifika.izAl(adres);
  if (iz == null) return null;
  if (!context.mounted) return '';
  final ayni = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder:
        (ctx) => AlertDialog(
          title: Text(L.t('ag.kod_baslik')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(L.t('ag.kod_metin', {'yer': L.t('ag.ofis_agi')}), style: const TextStyle(height: 1.5)),
                const SizedBox(height: 16),
                SelectableText(
                  TelSertifika.kod(iz),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L.t('giris.geri'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('ag.kod_ayni'))),
          ],
        ),
  );
  return ayni == true ? iz : '';
}

Future<void> yenidenGirisPenceresi(BuildContext context) async {
  final c = TextEditingController();
  final m = AgMotor.ornek;
  String? onayli;
  await showDialog<void>(
    context: context,
    builder:
        (ctx) => StatefulBuilder(
          builder: (ctx, yenile) {
            String? hata;
            return AlertDialog(
              title: Text(L.t('ag.yeniden_giris')),
              content: TextField(
                controller: c,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(labelText: L.t('giris.sifre'), errorText: hata),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('giris.geri'))),
                FilledButton(
                  onPressed: () async {
                    if (m.kodGerekli) {
                      onayli ??= await guvenlikKoduOnayi(ctx, m.anaAdres);
                      if (onayli == null && ctx.mounted) {
                        await m.adresiYenile();
                        if (ctx.mounted) onayli = await guvenlikKoduOnayi(ctx, m.anaAdres);
                      }
                      if (!ctx.mounted) return;
                      if ((onayli ?? '').isEmpty) {
                        if (onayli == null) snack(ctx, L.t('ag.ulasilamadi'));
                        onayli = null;
                        return;
                      }
                    }
                    final r = await m.yenidenGiris(c.text, iz: onayli);
                    if (!ctx.mounted) return;
                    if (r == null) {
                      Navigator.pop(ctx);
                    } else {
                      snack(ctx, switch (r) {
                        'hatali' => L.t('giris.yanlis', {'n': '-'}),
                        'yedek' => L.t('ag.katil_yedek_hata'),
                        _ => L.t('ag.ulasilamadi'),
                      });
                    }
                  },
                  child: Text(L.t('giris.giris')),
                ),
              ],
            );
          },
        ),
  );
}

// ---------------- Zarf ----------------

/// Sağ altta kapağı açılan küçük zarf; tıklanınca Mesajlar açılır.
class Zarf extends StatefulWidget {
  const Zarf({super.key, required this.mesaj, required this.onAc});
  final AgMesaj mesaj;
  final VoidCallback onAc;
  @override
  State<Zarf> createState() => _ZarfState();
}

class _ZarfState extends State<Zarf> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..forward();

  @override
  void didUpdateWidget(Zarf eski) {
    super.didUpdateWidget(eski);
    if (eski.mesaj.uuid != widget.mesaj.uuid) _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  double _aralik(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final m = AgMotor.ornek;
    final hareket = !MediaQuery.of(context).disableAnimations;
    final ek = widget.mesaj.ekler.length;
    final alt =
        widget.mesaj.tur == 'atama'
            ? widget.mesaj.metin
            : (ek > 0 ? L.t('ag.zarf_dosya', {'n': ek}) : widget.mesaj.metin);
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) {
        final t = hareket ? _a.value : 1.0;
        final gel = Curves.easeOutBack.transform(_aralik(t, 0, 0.2));
        final kapak = Curves.easeInOut.transform(_aralik(t, 0.22, 0.42));
        final mektup = Curves.easeOut.transform(_aralik(t, 0.36, 0.55));
        final sallan = t > 0.6 && t < 0.8 ? math.sin((t - 0.6) * 60) * 0.08 * (0.8 - t) * 5 : 0.0;
        return Opacity(
          opacity: gel.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - gel) * 40),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onAc,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      constraints: const BoxConstraints(maxWidth: 260),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF13284A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x80E9B94E)),
                        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 8))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            m.ad(widget.mesaj.kimden),
                            style: const TextStyle(color: MR.altinAcik, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          Text(
                            '$alt · ${L.t('ag.zarf_tikla')}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: MR.ikincil, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Transform.rotate(
                      angle: sallan,
                      child: SizedBox(
                        width: 64,
                        height: 52,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // mektup
                            Positioned(
                              left: 8,
                              right: 8,
                              top: 10 - mektup * 22,
                              height: 32,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFDF5),
                                  borderRadius: BorderRadius.circular(3),
                                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(height: 3, color: MR.altin),
                                    const SizedBox(height: 4),
                                    Container(height: 3, color: const Color(0xFFD6DCE6)),
                                    const SizedBox(height: 4),
                                    FractionallySizedBox(
                                      widthFactor: 0.6,
                                      child: Container(height: 3, color: const Color(0xFFD6DCE6)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // gövde
                            Positioned.fill(
                              top: 4,
                              child: ClipPath(
                                clipper: _GovdeKesici(),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [MR.altinAcik, MR.altin],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // kapak
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 4,
                              height: 28,
                              child: Transform(
                                alignment: Alignment.topCenter,
                                transform:
                                    Matrix4.identity()
                                      ..setEntry(3, 2, 0.004)
                                      ..rotateX(kapak * math.pi),
                                child: ClipPath(
                                  clipper: _KapakKesici(),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [Color(0xFFFFE9A8), MR.altin],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: -6,
                              right: -8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: MR.kirmizi,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: MR.zemin, width: 2),
                                ),
                                child: Text(
                                  '${math.max(ek, 1)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GovdeKesici extends CustomClipper<Path> {
  @override
  Path getClip(Size s) =>
      Path()
        ..moveTo(0, s.height * 0.18)
        ..lineTo(s.width / 2, s.height * 0.62)
        ..lineTo(s.width, s.height * 0.18)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close();
  @override
  bool shouldReclip(_GovdeKesici o) => false;
}

class _KapakKesici extends CustomClipper<Path> {
  @override
  Path getClip(Size s) =>
      Path()
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width / 2, s.height)
        ..close();
  @override
  bool shouldReclip(_KapakKesici o) => false;
}

// ---------------- Sorumlu, dosyalar, geçmiş ----------------

/// Kayda sorumlu atama (yönetici) ya da sorumlunun adı.
class SorumluSecici extends StatelessWidget {
  const SorumluSecici({super.key, required this.tablo, required this.kayit, required this.kayitAdi});
  final String tablo;
  final int? kayit;
  final String kayitAdi;
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (!m.ofis || kayit == null) return const SizedBox.shrink();
    final s = m.sorumlu(tablo, kayit);
    final kisiler = <String, String>{...m.adlar, m.ben: m.benAd};
    final icerik = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: s == null ? const Color(0x33FFFFFF) : const Color(0x8CE9B94E)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s != null) ...[Avatar(m.ad(s), boyut: 22, anahtar: s), const SizedBox(width: 7)],
          Text('${L.t('ag.sorumlu')}: ', style: const TextStyle(color: MR.soluk, fontSize: 12.5)),
          Text(
            s == null ? L.t('ag.atanmamis') : m.ad(s),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
          if (m.yonetici) const Icon(Icons.expand_more_rounded, size: 18, color: MR.soluk),
        ],
      ),
    );
    if (!m.yonetici) return icerik;
    return PopupMenuButton<String>(
      tooltip: L.t('ag.sorumlu_ata'),
      onSelected: (k) async {
        try {
          await m.sorumluAta(tablo, kayit!, k, kayitAdi: kayitAdi);
        } catch (_) {}
      },
      itemBuilder:
          (_) => [
            PopupMenuItem(value: '', child: Text(L.t('ag.atanmamis'))),
            for (final e in kisiler.entries)
              CheckedPopupMenuItem(value: e.key, checked: e.key == s, child: Text(e.value.isEmpty ? e.key : e.value)),
          ],
      child: icerik,
    );
  }
}

String boyutMetni(int b) {
  if (b >= 1024 * 1024) return '${L.sayi(b / 1024 / 1024, 1)} MB';
  if (b >= 1024) return '${(b / 1024).round()} KB';
  return '$b B';
}

Color dosyaRengi(String ad) {
  final u = ad.split('.').last.toLowerCase();
  return switch (u) {
    'pdf' => const Color(0xFFDC2626),
    'doc' || 'docx' => const Color(0xFF2563EB),
    'xls' || 'xlsx' || 'csv' => const Color(0xFF16A34A),
    'jpg' || 'jpeg' || 'png' || 'webp' || 'heic' => const Color(0xFF7C3AED),
    'zip' || 'rar' => const Color(0xFFD97706),
    _ => const Color(0xFF475569),
  };
}

class DosyaSimgesi extends StatelessWidget {
  const DosyaSimgesi(this.ad, {super.key, this.boyut = 38});
  final String ad;
  final double boyut;
  @override
  Widget build(BuildContext context) {
    final u = ad.contains('.') ? ad.split('.').last.toUpperCase() : '•';
    return Container(
      width: boyut,
      height: boyut,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: dosyaRengi(ad), borderRadius: BorderRadius.circular(boyut * 0.26)),
      child: Text(
        u.length > 4 ? u.substring(0, 4) : u,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: boyut * 0.28),
      ),
    );
  }
}

Future<void> dosyaAc(BuildContext context, AgEk e) async {
  final f = await AgMotor.ornek.ekDosyasi(e);
  if (!context.mounted) return;
  if (f == null) {
    snack(context, L.t('ag.dosya_alinamadi'));
    return;
  }
  await openUri(context, Uri.file(f.path));
}

/// Kayda bağlı dosyalar (mülk ya da müşteri): kimden, ne zaman; ekle, aç.
class KayitDosyalari extends StatefulWidget {
  const KayitDosyalari({super.key, required this.tablo, required this.kayit});
  final String tablo;
  final int kayit;
  @override
  State<KayitDosyalari> createState() => _KayitDosyalariState();
}

class _KayitDosyalariState extends State<KayitDosyalari> {
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    return FutureBuilder<List<Map<String, Object?>>>(
      future: m.belgeler(widget.tablo, widget.kayit),
      builder: (context, snap) {
        final l = snap.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CizgiDugme(
                '+ ${L.t('ag.dosya_ekle')}',
                yukseklik: 36,
                onTap: () async {
                  final sec = await FilePicker.platform.pickFiles(allowMultiple: true);
                  if (sec == null) return;
                  for (final x in sec.files) {
                    if (x.path == null) continue;
                    final r = await m.belgeEkle(widget.tablo, widget.kayit, File(x.path!));
                    if (r != null && context.mounted) snack(context, L.t('ag.cevrimdisi_dosya'));
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            if (l.isEmpty) SolukYazi(L.t('ag.dosya_yok')),
            for (final r in l)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    DosyaSimgesi(r['ad'] as String? ?? ''),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r['ad'] as String? ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          Text(
                            L.t('ag.gonderen_zaman', {
                              'ad': m.ad(r['gonderen'] as String? ?? ''),
                              'zaman': DateFormat(
                                'dd.MM.yyyy HH:mm',
                                L.intlYerel,
                              ).format(DateTime.fromMillisecondsSinceEpoch((r['zaman'] as int?) ?? 0)),
                            }),
                            style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed:
                          () => dosyaAc(
                            context,
                            AgEk(
                              anahtar: r['anahtar'] as String? ?? '',
                              ad: r['ad'] as String? ?? '',
                              boyut: (r['boyut'] as int?) ?? 0,
                            ),
                          ),
                      child: Text(L.t('ag.ac'), style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Alan adlarının okunur karşılığı (geçmiş için).
String alanAdi(String k) => switch (k) {
  'fiyat' => L.t('masaustu.fiyat'),
  'durum' => L.t('masaustu.durum'),
  'baslik' => L.t('ag.alan_baslik'),
  'ad' => L.t('masaustu.ad'),
  'telefon' => L.t('masaustu.telefon'),
  'asama' => L.t('masaustu.asama'),
  'yetki_bitis' => L.t('masaustu.yetki_bitisi'),
  'm2' => 'm²',
  'oda' => L.t('masaustu.oda'),
  'notlar' => L.t('ag.alan_not'),
  'fotolar' => L.t('ag.fotograflar'),
  'kapanis_fiyat' => L.t('masaustu.bedel'),
  'komisyon_tahsil' => L.t('masaustu.tahsil'),
  'baslangic' => L.t('ag.alan_zaman'),
  _ => k,
};

String _deger(String alan, Object? v) {
  if (v == null || '$v'.isEmpty) return '—';
  if (alan == 'fiyat' || alan == 'kapanis_fiyat' || alan == 'komisyon_tahsil') {
    final n = v is num ? v : num.tryParse('$v');
    if (n != null) return kisaTl(n);
  }
  if (alan == 'fotolar') return '${'$v'.split('"ad"').length - 1}';
  if (alan == 'durum') return durumAdi('$v');
  final d = DateTime.tryParse('$v');
  if (d != null && '$v'.contains('T')) return DateFormat('dd.MM.yyyy HH:mm', L.intlYerel).format(d);
  final s = '$v';
  return s.length > 40 ? '${s.substring(0, 40)}…' : s;
}

/// Bir olayın tek satırlık açıklaması: "fiyatı 12,5 M → 12,2 M ₺ yaptı".
String olayMetni(AgOlay o) {
  if (o.islem == 'ekle') return L.t('ag.olay_ekledi', {'ad': '${o.fark['_ad']?.last ?? ''}'});
  if (o.islem == 'sil') return L.t('ag.olay_sildi', {'ad': '${o.fark['_ad']?.first ?? ''}'});
  final alanlar = o.fark.keys.where((k) => k != '_ad').toList();
  if (alanlar.isEmpty) return L.t('ag.olay_guncelledi');
  final k = alanlar.first;
  final ilk = L.t('ag.olay_degistirdi', {
    'alan': alanAdi(k),
    'eski': _deger(k, o.fark[k]!.first),
    'yeni': _deger(k, o.fark[k]!.last),
  });
  return alanlar.length > 1 ? '$ilk ${L.t('ag.olay_ve_n', {'n': alanlar.length - 1})}' : ilk;
}

/// Kaydın geçmişi: kim, ne zaman, neyi değiştirdi.
class KayitGecmisi extends StatelessWidget {
  const KayitGecmisi({super.key, required this.tablo, required this.kayit});
  final String tablo;
  final int kayit;
  @override
  Widget build(BuildContext context) {
    final m = context.watch<AgMotor>();
    if (!m.yetkili(Yetki.gecmis)) return SolukYazi(L.t('ag.yetki_yok'));
    return FutureBuilder<List<AgOlay>?>(
      future: m.gecmis(tablo, kayit),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(color: MR.altin));
        }
        final l = snap.data;
        if (l == null) return SolukYazi(L.t('ag.gecmis_cevrimdisi'));
        if (l.isEmpty) return SolukYazi(L.t('ag.gecmis_yok'));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final o in l) OlaySatiri(o)]);
      },
    );
  }
}

class OlaySatiri extends StatelessWidget {
  const OlaySatiri(this.o, {super.key, this.kayitAdi});
  final AgOlay o;
  final String? kayitAdi;
  @override
  Widget build(BuildContext context) {
    final m = AgMotor.ornek;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(m.ad(o.kim), boyut: 28, anahtar: o.kim),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${m.ad(o.kim)} ',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 13),
                      ),
                      if (kayitAdi != null)
                        TextSpan(text: '$kayitAdi · ', style: const TextStyle(color: MR.altinAcik, fontSize: 13)),
                      TextSpan(text: olayMetni(o), style: const TextStyle(color: MR.ikincil, fontSize: 13)),
                    ],
                  ),
                ),
                Text(
                  DateFormat('dd.MM.yyyy HH:mm', L.intlYerel).format(o.zaman),
                  style: const TextStyle(color: MR.soluk, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ana bilgisayarda yedek alınamadıysa herkesin ekranında kırmızı uyarı.
class YedekUyarisi extends StatelessWidget {
  const YedekUyarisi({super.key, required this.motor, this.kisa = false});
  final AgMotor motor;
  final bool kisa;
  @override
  Widget build(BuildContext context) {
    final h = motor.yedekHata;
    if (h == null) return const SizedBox.shrink();
    final parca = h.split('|');
    final zaman = DateTime.tryParse(parca.first);
    final neden = parca.length > 1 && parca[1] == 'disk' ? L.t('ag.yedek_disk') : L.t('ag.yedek_diger');
    final ben = !motor.bagliMod;
    return Container(
      margin: EdgeInsets.only(top: kisa ? 0 : 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x26FB7185),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x99FB7185)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFFDA4AF), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${L.t('ag.yedek_alinamadi')}: $neden'
                  '${zaman == null ? '' : ' · ${DateFormat('d MMM HH:mm', L.intlYerel).format(zaman)}'}',
                  style: const TextStyle(color: Color(0xFFFECDD3), fontWeight: FontWeight.w800),
                ),
                if (!kisa)
                  Text(
                    ben ? L.t('ag.yedek_cozum') : L.t('ag.yedek_bildir'),
                    style: const TextStyle(color: Color(0xFFFBD5DA), fontSize: 12.5),
                  ),
              ],
            ),
          ),
          if (ben && !kisa)
            CizgiDugme(L.t('ag.tekrar_dene'), yukseklik: 34, onTap: () => motor.otoYedekKontrol(zorla: true)),
        ],
      ),
    );
  }
}
