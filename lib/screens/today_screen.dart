import '../l10n.dart';
import '../tur.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../geri_bildirim.dart';
import '../hizli_islem.dart';
import '../kesif.dart';
import '../kisayollar.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'ana_kart.dart';
import 'customers_screen.dart';
import 'tema_menusu.dart';
import 'plan_screen.dart';
import 'profile_screen.dart';
import 'paywall.dart';
import 'portfolio_screen.dart';
import '../yatay.dart';

/// Ücretsiz kullanıcıya ana ekranın üstünde görünen "Pro'ya geç" şeridi; satın alma ekranını açar.
class ProSeridi extends StatelessWidget {
  const ProSeridi({super.key});

  @override
  Widget build(BuildContext context) {
    const yazi = Color(0xFF0B1F3A);
    return Kart(
      color: kAltin,
      margin: const EdgeInsets.only(top: 8, bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: () => showPaywall(context),
      child: Row(children: [
        const Icon(Icons.workspace_premium_rounded, color: yazi, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(L.t('profile.pro_ya_gec'),
                style: const TextStyle(color: yazi, fontWeight: FontWeight.w800, fontSize: 16)),
            Text(L.t('paywall.sinirlari_kaldirin_musteriye_giden'),
                style: const TextStyle(color: yazi, fontSize: 12.5, height: 1.3)),
          ]),
        ),
        const Icon(Icons.chevron_right, color: yazi),
      ]),
    );
  }
}

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  static String selam(DateTime now) {
    if (now.hour < 5) return L.t('today.iyi_geceler');
    if (now.hour < 12) return L.t('today.gunaydin');
    if (now.hour < 18) return L.t('today.iyi_gunler');
    return L.t('today.iyi_aksamlar');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final due = s.hatirlaticilar
        .where((h) => !h.yapildi && h.zaman.isBefore(endOfToday))
        .toList();

    final expiring = s.mulkler
        .where((m) =>
            m.durum == 'aktif' &&
            m.yetkiBitis != null &&
            m.yetkiBitis!.difference(now).inDays <= 30)
        .toList()
      ..sort((a, b) => a.yetkiBitis!.compareTo(b.yetkiBitis!));

    final matches = <MapEntry<Mulk, int>>[];
    for (final m in s.mulkler.where((m) => m.durum == 'aktif')) {
      final n = s.eslesmelerMulk(m).where((r) => r.exact).length;
      if (n > 0) matches.add(MapEntry(m, n));
    }
    matches.sort((a, b) => b.value.compareTo(a.value));

    final takip = s.modul('oneriler') ? s.takipEdilecekler(now) : const <Musteri>[];
    final oneri = s.modul('oneriler');
    final geriBekleyen = oneri ? s.geriBildirimBekleyen(now) : const <Randevu>[];
    final durgun = oneri ? s.durgunMulkler(now) : const <Mulk>[];

    final siradaki = Randevu.siradaki(s.randevular, now);
    // Hatırlatıcılarda bugünün randevuları ve (bugün yoksa) sıradaki randevu görünür.
    final bugunRandevu = Randevu.bugunBekleyenler(s.randevular, now);
    if (siradaki != null && !bugunRandevu.contains(siradaki)) bugunRandevu.add(siradaki);
    final bekleyen = due.length + bugunRandevu.length;
    final aktif = s.mulkler.where((m) => m.durum == 'aktif').length;
    final ad = s.adSoyad.trim();

    final ozetKart = YerineKay(ad: 'bugun-kart', child: KeyedSubtree(
              key: turKartAnahtari,
              child: AnaKart(
              profilAnahtari: turProfilAnahtari,
              profilFoto: s.ayar['profil_foto'] ?? '',
              pro: s.isPro,
              kurPaneli: s.modul('kur_paneli'),
              ad: ad, // tam ad; sığmazsa kayan yazı olur
              selam: selam(now),
              onProfil: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
              ),
            ));
    final ozet = YerineKay(ad: 'bugun-ozet', sira: 4, child: KeyedSubtree(
              key: turOzetAnahtari,
              child: _Ozet(
                aktif: aktif,
                musteri: s.musteriler.length,
                yetki: expiring.length,
              ),
            ));

    return Scaffold(
      // Keşif kartı dururken aynı işler zaten kartta; düğme kartın "Dene"lerini örtmesin.
      floatingActionButton: kesifGorunur(s) ? null : const HizliIslemDugmesi(),
      body: SafeArea(
        child: ListView(
          // Alt boşluk: hızlı işlem düğmesi son kartı örtmesin.
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            const UstDugmeler(),
            if (yatayTelefon(context))
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ozetKart, ozet])),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (!s.isPro) const YerineKay(ad: 'bugun-pro', sira: 1, child: ProSeridi()),
                    const YerineKay(ad: 'bugun-kesif', sira: 2, child: KesifKarti()),
                    const YerineKay(ad: 'bugun-kisayol', sira: 3, child: KisayolIzgarasi()),
                  ]),
                ),
              ])
            else ...[
              if (!s.isPro) const YerineKay(ad: 'bugun-pro', sira: 1, child: ProSeridi()),
              ozetKart,
              const YerineKay(ad: 'bugun-kesif', sira: 2, child: KesifKarti()),
              const YerineKay(ad: 'bugun-kisayol', sira: 3, child: KisayolIzgarasi()),
              const SizedBox(height: 8),
              ozet,
            ],
            Bolum(L.t('today.hatirlaticilar'), sayi: bekleyen == 0 ? null : bekleyen),
            if (bekleyen == 0)
              _Bos(L.t('today.bugun_icin_bekleyen_hatirlatici_ve')),
            for (final r in bugunRandevu)
              _RandevuSatiri(
                r: r,
                musteri: s.musteriById(r.musteriId)?.ad,
                gecti: !r.bitis.isAfter(now),
                onYapildi: () => s.toggleRandevu(r),
                onAc: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const PlanScreen())),
              ),
            if (due.isNotEmpty)
              for (final h in due)
                Kart(
                  padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
                  child: CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: Renk.lacivertDolgu,
                    value: h.yapildi,
                    onChanged: (_) => s.toggleHatirlatici(h),
                    title: Text(h.metin,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${s.musteriById(h.musteriId)?.ad ?? L.t('models.genel')} · ${fmtDateTime(h.zaman)}'
                        '${h.zaman.isBefore(now) ? ' · ${L.t('plan.suresi_gecti')}' : ''}'),
                    secondary: h.musteriId == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        MusteriDetailScreen(id: h.musteriId!))),
                          ),
                  ),
                ),
            if (geriBekleyen.isNotEmpty) ...[
              Bolum(L.t('gb.baslik'), sayi: geriBekleyen.length),
              for (final r in geriBekleyen.take(5))
                Kart(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.gorunenBaslik, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                          [
                            fmtDateTime(r.baslangic),
                            if (s.musteriById(r.musteriId) != null) s.musteriById(r.musteriId)!.ad,
                          ].join(' · '),
                          style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        for (final i in ilgiTurleri)
                          ActionChip(
                            label: Text(ilgiAdi(i)),
                            onPressed: () => geriBildirimSor(context, s, r, ilk: i),
                          ),
                      ]),
                    ],
                  ),
                ),
            ],
            if (durgun.isNotEmpty) ...[
              Bolum(L.t('durgun.baslik'), sayi: durgun.length),
              for (final m in durgun.take(5))
                Kart(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
                  child: ListTile(
                    leading: const Icon(Icons.hourglass_bottom_rounded, color: Color(0xFFF59E0B)),
                    title: Text(m.baslik, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(L.t('durgun.metin', {'gun': now.difference(m.olusturma).inDays})),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => MulkDetailScreen(id: m.id!))),
                  ),
                ),
            ],
            if (takip.isNotEmpty) ...[
              Bolum(L.t('takip.baslik'), sayi: takip.length),
              for (final k in takip.take(5))
                Kart(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => MusteriDetailScreen(id: k.id!))),
                  child: Row(
                    children: [
                      Icon(Icons.phone_callback_rounded, color: Renk.soluk),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(k.ad,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      Hap(
                          L.t('takip.n_gun', {
                            'n': now.difference(s.sonTemas[k.id] ?? k.olusturma).inDays,
                          }),
                          ton: HapTonu.kirmizi),
                    ],
                  ),
                ),
            ],
            Bolum(L.t('today.yetki_suresi_dolacaklar'), sayi: expiring.isEmpty ? null : expiring.length),
            if (expiring.isEmpty)
              _Bos(L.t('today.onumuzdeki_30_gunde_biten_yetki'))
            else
              for (final m in expiring)
                Kart(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: m.id!))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.baslik,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text(L.t('today.bitis_tarih', {'tarih': fmtDate(m.yetkiBitis!)}),
                                style: TextStyle(
                                    color: Renk.soluk, fontSize: 13)),
                          ],
                        ),
                      ),
                      Hap(_kalan(m.yetkiBitis!, now), ton: HapTonu.kirmizi),
                    ],
                  ),
                ),
            Bolum(L.t('today.musteri_eslesmesi_olanlar'), sayi: matches.isEmpty ? null : matches.length),
            if (matches.isEmpty)
              _Bos(L.t('today.eslesme_yok_musterilere_talep_ekle'))
            else
              for (final e in matches.take(5))
                Kart(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => MulkDetailScreen(id: e.key.id!))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.key.baslik,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text(tl(e.key.fiyat),
                                style: Yazi.fiyat.copyWith(fontSize: 14)),
                          ],
                        ),
                      ),
                      Hap(L.t('today.n_musteri', {'n': e.value}), ton: HapTonu.lacivert),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  static String _kalan(DateTime bitis, DateTime now) {
    final g = bitis.difference(now).inDays;
    if (bitis.isBefore(now)) return L.t('today.suresi_doldu');
    if (g == 0) return L.t('today.bugun_bitiyor');
    return L.t('today.n_gun_kaldi', {'n': g});
  }
}

/// Bugünkü bir randevu: işaretlenince "yapıldı" olur ve listeden düşer; dokununca ajanda açılır.
class _RandevuSatiri extends StatelessWidget {
  const _RandevuSatiri({
    required this.r,
    required this.musteri,
    required this.gecti,
    required this.onYapildi,
    required this.onAc,
  });
  final Randevu r;
  final String? musteri;
  final bool gecti;
  final VoidCallback onYapildi;
  final VoidCallback onAc;

  @override
  Widget build(BuildContext context) {
    final t = r.turBilgi;
    final saat =
        '${r.baslangic.hour.toString().padLeft(2, '0')}:${r.baslangic.minute.toString().padLeft(2, '0')}';
    final simdi = DateTime.now();
    final fark = DateTime(r.baslangic.year, r.baslangic.month, r.baslangic.day)
        .difference(DateTime(simdi.year, simdi.month, simdi.day))
        .inDays;
    final zaman = fark == 0
        ? saat
        : fark == 1
            ? L.t('ana_kart.yarin_saat', {'saat': saat})
            : '${DateFormat('d MMM', L.intlYerel).format(r.baslangic)} $saat';
    return Kart(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: Renk.lacivertDolgu,
        value: r.yapildi,
        onChanged: (_) => onYapildi(),
        title: Text('$zaman · ${r.gorunenBaslik}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          if (r.baslik.trim().isNotEmpty) t.ad,
          if (musteri != null && musteri!.isNotEmpty) musteri!,
          if (gecti) L.t('today.saati_gecti'),
        ].join(' · ')),
        secondary: IconButton(
          tooltip: L.t('today.ajandada_ac'),
          icon: Icon(t.simge, color: t.renk),
          onPressed: onAc,
        ),
      ),
    );
  }
}

class _Bos extends StatelessWidget {
  const _Bos(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
        child: Text(text, style: TextStyle(color: Renk.soluk)),
      );
}

/// Lacivert özet paneli: üç sayı.
class _Ozet extends StatefulWidget {
  const _Ozet({required this.aktif, required this.musteri, required this.yetki});
  final int aktif, musteri, yetki;

  @override
  State<_Ozet> createState() => _OzetState();
}

class _OzetState extends State<_Ozet> with SingleTickerProviderStateMixin {
  static const _altin = Color(0xFFE9B94E);

  /// Kartın üstünden ara sıra geçen ince parıltı; "animasyonları azalt" açıksa durur.
  late final AnimationController _parilti =
      AnimationController(vsync: this, duration: const Duration(seconds: 7));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final azalt = MediaQuery.of(context).disableAnimations;
    if (azalt) {
      _parilti.stop();
    } else if (!_parilti.isAnimating) {
      _parilti.repeat();
    }
  }

  @override
  void dispose() {
    _parilti.dispose();
    super.dispose();
  }

  Widget _hucre(String etiket, int n, IconData simge, int sira, {bool uyari = false}) {
    final uyariVar = uyari && n > 0;
    final vurgu = uyariVar ? const Color(0xFFFF8A9A) : _altin;
    return Expanded(
      child: TweenAnimationBuilder<double>(
        // Açılışta sırayla belirir; sayı değişince yeni değere doğru yeniden sayar.
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 520 + sira * 160),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: vurgu.withValues(alpha: 0.14),
                border: Border.all(color: vurgu.withValues(alpha: 0.45)),
              ),
              child: Icon(simge, size: 16, color: vurgu),
            ),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: n.toDouble()),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Text('${v.round()}',
                  style: TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 36,
                      height: 1.1,
                      shadows: [Shadow(color: vurgu.withValues(alpha: 0.35), blurRadius: 14)],
                      color: uyariVar ? const Color(0xFFFF8A9A) : Colors.white)),
            ),
            const SizedBox(height: 4),
            Text(etiket,
                style: const TextStyle(color: Color(0xFFB9C6DD), fontSize: 12, height: 1.2)),
          ],
        ),
      ),
    );
  }

  Widget _ayrac() => Container(
        width: 1,
        height: 78,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.22),
              Colors.white.withValues(alpha: 0),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Renk.lacivertDolgu, Renk.lacivertOrta],
              ),
              boxShadow: [
                BoxShadow(
                    color: Renk.lacivertDolgu.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 8)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    width: 18,
                    height: 2,
                    decoration: BoxDecoration(
                        color: _altin, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 8),
                  Text(L.t('today.portfoyun'),
                      style: const TextStyle(
                          color: Color(0xFFB9C6DD),
                          fontSize: 11,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _hucre(L.t('today.aktif_mulk'), widget.aktif, Icons.apartment_rounded, 0),
                    _ayrac(),
                    _hucre(L.t('today.musteri'), widget.musteri, Icons.groups_rounded, 1),
                    _ayrac(),
                    _hucre(L.t('today.yetkisi_biten'), widget.yetki,
                        Icons.hourglass_bottom_rounded, 2,
                        uyari: true),
                  ],
                ),
              ],
            ),
          ),
          // Sağ üst köşede yumuşak altın ışık.
          Positioned(
            right: -40,
            top: -50,
            child: IgnorePointer(
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    _altin.withValues(alpha: 0.20),
                    _altin.withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
          ),
          // Ara sıra soldan sağa geçen ince parıltı.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _parilti,
                builder: (context, _) {
                  final t = _parilti.value;
                  // Çevrimin ilk %35'inde geçer, kalanında bekler.
                  if (t > 0.35) return const SizedBox.shrink();
                  final k = Curves.easeInOut.transform(t / 0.35);
                  return FractionallySizedBox(
                    alignment: Alignment(-1.6 + 3.2 * k, 0),
                    widthFactor: 0.28,
                    heightFactor: 1.8,
                    child: Transform.rotate(
                      angle: 0.35,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.10),
                            Colors.white.withValues(alpha: 0),
                          ]),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
