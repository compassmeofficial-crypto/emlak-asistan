import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../theme.dart';
import 'gokyuzu.dart';

const _altinAcik = Color(0xFFFBE9B0);
const _altin = Color(0xFFD8AE55);

/// Web demosunda `?saat=13` ile gündüz/gece görünümü denenebilir; telefonda hep gerçek saat.
DateTime _varsayilanSimdi() {
  final n = DateTime.now();
  if (kIsWeb) {
    final h = int.tryParse(Uri.base.queryParameters['saat'] ?? '');
    if (h != null && h >= 0 && h < 24) return DateTime(n.year, n.month, n.day, h, n.minute, n.second);
  }
  return n;
}

/// Bugün ekranının üstündeki karşılama kartı: selam, canlı saat (saniyeli),
/// tarih ve sıradaki randevu. Saat yalnızca ekran açıkken, her saniye yenilenir.
class AnaKart extends StatefulWidget {
  const AnaKart({
    super.key,
    required this.ad,
    required this.selam,
    this.siradaki,
    this.siradakiMusteri,
    this.onProfil,
    this.onSiradaki,
    this.simdi = _varsayilanSimdi,
  });

  final String ad;
  final String selam;
  final Randevu? siradaki;
  final String? siradakiMusteri;
  final VoidCallback? onProfil;
  final VoidCallback? onSiradaki;

  /// Testte sahte saat verebilmek için.
  final DateTime Function() simdi;

  @override
  State<AnaKart> createState() => _AnaKartState();
}

class _AnaKartState extends State<AnaKart> with SingleTickerProviderStateMixin {
  Timer? _t;
  late final AnimationController _zaman =
      AnimationController(vsync: this, duration: const Duration(seconds: 120));
  late DateTime _now = widget.simdi();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = widget.simdi());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sistem "animasyonları azalt" açıksa gökyüzü sabit kalır.
    if (MediaQuery.of(context).disableAnimations) {
      _zaman.stop();
    } else if (!_zaman.isAnimating) {
      _zaman.repeat();
    }
  }

  @override
  void dispose() {
    _zaman.dispose();
    _t?.cancel();
    super.dispose();
  }

  String _siradakiMetin(Randevu r) {
    final saat = DateFormat('HH:mm').format(r.baslangic);
    final gun = DateTime(r.baslangic.year, r.baslangic.month, r.baslangic.day);
    final bugun = DateTime(_now.year, _now.month, _now.day);
    final fark = gun.difference(bugun).inDays;
    final ne = fark == 0 ? 'Bugün $saat' : (fark == 1 ? 'Yarın $saat' : '${DateFormat('d MMM', 'tr_TR').format(r.baslangic)} $saat');
    final devam = !r.baslangic.isAfter(_now);
    return '${devam ? 'Şimdi' : ne} · ${r.gorunenBaslik}'
        '${widget.siradakiMusteri == null ? '' : ' · ${widget.siradakiMusteri}'}';
  }

  @override
  Widget build(BuildContext context) {
    final hm = DateFormat('HH:mm').format(_now);
    final sn = DateFormat('ss').format(_now);
    final tarih = DateFormat('EEEE, d MMMM y', 'tr_TR').format(_now);
    final ad = widget.ad.isEmpty ? 'Hoş geldiniz' : widget.ad;
    final r = widget.siradaki;
    final faz = GunesZamani.faz(_now);
    final ikinci = Color.lerp(const Color(0xFFB9C6DD), Colors.white, faz)!;
    const golge = [Shadow(color: Color(0x55000000), blurRadius: 6)];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _altin.withValues(alpha: 0.35)),
        boxShadow: const [BoxShadow(color: Color(0x330B1F3A), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: GokyuzuPainter(
                  faz: faz,
                  zaman: _zaman,
                  hareketli: !MediaQuery.of(context).disableAnimations,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
            child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.selam,
                        style: TextStyle(color: ikinci, fontSize: 14, shadows: golge)),
                    const SizedBox(height: 2),
                    Text(ad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: Yazi.serif,
                            fontWeight: FontWeight.w700,
                            fontSize: 24,
                            color: Colors.white)),
                  ],
                ),
              ),
              if (widget.onProfil != null)
                IconButton(
                  tooltip: 'Profil',
                  onPressed: widget.onProfil,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.10),
                    foregroundColor: _altinAcik,
                  ),
                  icon: const Icon(Icons.person_outline),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(hm,
                  key: const ValueKey('saat-dk'),
                  style: const TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 56,
                      height: 1,
                      color: Colors.white)),
              const SizedBox(width: 6),
              Text(':$sn',
                  key: const ValueKey('saat-sn'),
                  style: const TextStyle(
                      fontFamily: Yazi.serif,
                      fontWeight: FontWeight.w700,
                      fontSize: 28,
                      height: 1,
                      color: Color.lerp(_altin, const Color(0xFFFFEFB8), faz))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 28, height: 2, color: _altin),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tarih.isEmpty ? tarih : tarih[0].toUpperCase() + tarih.substring(1),
                  style: TextStyle(color: ikinci, fontSize: 14, letterSpacing: 0.3, shadows: golge),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onSiradaki,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(r?.turBilgi.simge ?? Icons.event_available_outlined,
                      color: _altinAcik, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      r == null ? 'Planlanmış randevu yok' : _siradakiMetin(r),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: ikinci),
                ],
              ),
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}
