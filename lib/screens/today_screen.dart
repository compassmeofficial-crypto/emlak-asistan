import '../tur.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import 'ana_kart.dart';
import 'customers_screen.dart';
import 'plan_screen.dart';
import 'profile_screen.dart';
import '../yedek.dart';
import '../yedek_uyari.dart';
import 'portfolio_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  static String selam(DateTime now) {
    if (now.hour < 12) return 'Günaydın';
    if (now.hour < 18) return 'İyi günler';
    return 'İyi akşamlar';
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

    final siradaki = Randevu.siradaki(s.randevular, now);
    // Üst karttaki sıradaki randevu aşağıdaki listede de görünsün diye bugünün randevuları da sayılır.
    final bugunRandevu = Randevu.bugunBekleyenler(s.randevular, now);
    final bekleyen = due.length + bugunRandevu.length;
    final aktif = s.mulkler.where((m) => m.durum == 'aktif').length;
    final ad = s.adSoyad.trim();
    final ilkAd = ad.isEmpty ? '' : ad.split(RegExp(r'\s+')).first;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            KeyedSubtree(
              key: turKartAnahtari,
              child: AnaKart(
              profilAnahtari: turProfilAnahtari,
              ad: ilkAd,
              selam: selam(now),
              siradaki: siradaki,
              siradakiMusteri: s.musteriById(siradaki?.musteriId)?.ad,
              onProfil: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
              onSiradaki: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const PlanScreen())),
              ),
            ),
            if (yedekHatirlatmaGerekli(
                s.sonYedek, now, s.mulkler.length + s.musteriler.length)) ...[
              const SizedBox(height: 12),
              YedekUyarisi(
                durum: yedekDurumMetni(s.sonYedek, now),
                onYedekle: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
              ),
            ],
            const SizedBox(height: 18),
            KeyedSubtree(
              key: turOzetAnahtari,
              child: _Ozet(
                aktif: aktif,
                musteri: s.musteriler.length,
                yetki: expiring.length,
              ),
            ),
            Bolum('Hatırlatıcılar', sayi: bekleyen == 0 ? null : bekleyen),
            if (bekleyen == 0)
              const _Bos('Bugün için bekleyen hatırlatıcı veya randevu yok.'),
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
                    activeColor: Renk.lacivert,
                    value: h.yapildi,
                    onChanged: (_) => s.toggleHatirlatici(h),
                    title: Text(h.metin,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${s.musteriById(h.musteriId)?.ad ?? 'Genel'} · ${fmtDateTime(h.zaman)}'
                        '${h.zaman.isBefore(now) ? ' · gecikti' : ''}'),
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
            Bolum('Yetki süresi dolacaklar', sayi: expiring.isEmpty ? null : expiring.length),
            if (expiring.isEmpty)
              const _Bos('Önümüzdeki 30 günde biten yetki yok.')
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
                            Text('Bitiş: ${fmtDate(m.yetkiBitis!)}',
                                style: const TextStyle(
                                    color: Renk.soluk, fontSize: 13)),
                          ],
                        ),
                      ),
                      Hap(_kalan(m.yetkiBitis!, now), ton: HapTonu.kirmizi),
                    ],
                  ),
                ),
            Bolum('Müşteri eşleşmesi olanlar', sayi: matches.isEmpty ? null : matches.length),
            if (matches.isEmpty)
              const _Bos('Eşleşme yok. Müşterilere talep ekleyince burada görünür.')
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
                      Hap('${e.value} müşteri', ton: HapTonu.lacivert),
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
    if (bitis.isBefore(now)) return 'Süresi doldu';
    if (g == 0) return 'Bugün bitiyor';
    return '$g gün kaldı';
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
    return Kart(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: Renk.lacivert,
        value: r.yapildi,
        onChanged: (_) => onYapildi(),
        title: Text('$saat · ${r.gorunenBaslik}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          if (r.baslik.trim().isNotEmpty) t.ad,
          if (musteri != null && musteri!.isNotEmpty) musteri!,
          if (gecti) 'saati geçti',
        ].join(' · ')),
        secondary: IconButton(
          tooltip: 'Ajandada aç',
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
        child: Text(text, style: const TextStyle(color: Renk.soluk)),
      );
}

/// Lacivert özet paneli: üç sayı.
class _Ozet extends StatelessWidget {
  const _Ozet({required this.aktif, required this.musteri, required this.yetki});
  final int aktif, musteri, yetki;

  @override
  Widget build(BuildContext context) {
    Widget hucre(String etiket, int n, {bool uyari = false}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$n',
                  style: TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 34,
                      height: 1.1,
                      color: uyari && n > 0
                          ? const Color(0xFFFF8A9A)
                          : Colors.white)),
              const SizedBox(height: 4),
              Text(etiket,
                  style: const TextStyle(
                      color: Color(0xFFB9C6DD), fontSize: 12, height: 1.2)),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        color: Renk.lacivert,
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Renk.lacivert, Renk.lacivertOrta],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PORTFÖYÜN',
              style: TextStyle(
                  color: Color(0xFFB9C6DD),
                  fontSize: 11,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              hucre('Aktif mülk', aktif),
              hucre('Müşteri', musteri),
              hucre('Yetkisi biten', yetki, uyari: true),
            ],
          ),
        ],
      ),
    );
  }
}
