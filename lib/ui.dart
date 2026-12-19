import 'package:flutter/material.dart';

import 'theme.dart';

/// Beyaz, ince çizgili, gölgesiz kart. Dokunulabilirse mürekkep efekti verir.
class Kart extends StatelessWidget {
  const Kart({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.color = Renk.yuzey,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Padding(
      padding: margin,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: Renk.cizgi),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum HapTonu { lacivert, kirmizi, notr, dolu }

/// Küçük durum etiketi.
class Hap extends StatelessWidget {
  const Hap(this.text, {super.key, this.ton = HapTonu.notr});
  final String text;
  final HapTonu ton;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (ton) {
      HapTonu.lacivert => (Renk.lacivertAcik, Renk.lacivert),
      HapTonu.kirmizi => (Renk.kirmiziAcik, Renk.kirmizi),
      HapTonu.dolu => (Renk.kirmizi, Colors.white),
      HapTonu.notr => (Renk.notrAcik, Renk.soluk),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: fg, height: 1.2)),
    );
  }
}

/// İsmin baş harfleriyle yuvarlak simge.
class Avatar extends StatelessWidget {
  const Avatar(this.ad, {super.key, this.boyut = 44});
  final String ad;
  final double boyut;

  String get _harfler {
    final p = ad.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p.first.substring(0, 1).toUpperCase();
    return (p.first.substring(0, 1) + p.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: boyut,
      height: boyut,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
          color: Renk.lacivertAcik, shape: BoxShape.circle),
      child: Text(_harfler,
          style: TextStyle(
              fontFamily: Yazi.serif,
              fontWeight: FontWeight.w700,
              color: Renk.lacivert,
              fontSize: boyut * 0.36)),
    );
  }
}

/// Simgeli yuvarlak rozet (araç kartları için).
class SimgeRozet extends StatelessWidget {
  const SimgeRozet(this.icon, {super.key, this.boyut = 44});
  final IconData icon;
  final double boyut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: boyut,
      height: boyut,
      decoration: BoxDecoration(
          color: Renk.lacivertAcik, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: Renk.lacivert, size: boyut * 0.5),
    );
  }
}

/// Bölüm başlığı: serif, altında seyrek kırmızı çizgi.
class Bolum extends StatelessWidget {
  const Bolum(this.text, {super.key, this.sayi});
  final String text;
  final int? sayi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Row(
        children: [
          Container(width: 4, height: 18, color: Renk.kirmizi),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontFamily: Yazi.serif,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Renk.lacivert)),
          ),
          if (sayi != null) Hap('$sayi', ton: HapTonu.lacivert),
        ],
      ),
    );
  }
}
