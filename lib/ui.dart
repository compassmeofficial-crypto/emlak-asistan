import 'package:flutter/material.dart';

import 'l10n.dart';
import 'theme.dart';

/// Marka altını: logo ve vurgular.
const kAltin = Color(0xFFE9B94E);
const kAltinAcik = Color(0xFFFFD98A);

/// Beyaz, ince çizgili kart. İlk görünüşte yumuşakça belirip yukarı kayar; dokunulabilirse
/// basılınca hafifçe küçülür ve altın mürekkep efekti verir.
class Kart extends StatefulWidget {
  const Kart({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 10),
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? color;

  @override
  State<Kart> createState() => _KartState();
}

class _KartState extends State<Kart> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    final animasyon = !MediaQuery.of(context).disableAnimations;
    Widget kart = Material(
      color: widget.color ?? Renk.yuzey,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: _basili ? kAltin.withValues(alpha: 0.8) : Renk.cizgi),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: widget.onTap == null ? null : (v) => setState(() => _basili = v),
        splashColor: kAltin.withValues(alpha: 0.18),
        highlightColor: kAltin.withValues(alpha: 0.06),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    if (widget.onTap != null) {
      kart = AnimatedScale(
        scale: _basili ? 0.98 : 1,
        duration: const Duration(milliseconds: 120),
        child: kart,
      );
    }
    if (animasyon) {
      kart = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, t, c) => Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: c),
        ),
        child: kart,
      );
    }
    return Padding(padding: widget.margin, child: kart);
  }
}

/// Bölüm başlığının solundaki altın çizgi: açılınca aşağıdan yukarı dolar.
class AltinCizgi extends StatelessWidget {
  const AltinCizgi({super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: MediaQuery.of(context).disableAnimations ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutBack,
      builder: (context, t, _) => Container(
        width: 4,
        height: 18 * t.clamp(0.0, 1.2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [kAltinAcik, kAltin, Color(0xFFB98A2C)],
          ),
          boxShadow: [BoxShadow(color: kAltin.withValues(alpha: 0.5), blurRadius: 6)],
        ),
      ),
    );
  }
}

/// İşlem düğmelerini iki sütunlu düzgün bir ızgarada dizer.
class IslemIzgarasi extends StatelessWidget {
  const IslemIzgarasi({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 10) / 2;
      // Dar ekranda "Sözleşmeler" gibi tek kelimeler bölünmesin, uzun yazı düğmeden taşmasın: iç boşluk azaltılır.
      final t = Theme.of(context);
      const bosluk = WidgetStatePropertyAll<EdgeInsetsGeometry>(EdgeInsets.symmetric(horizontal: 8, vertical: 6));
      return Theme(
        data: t.copyWith(
          filledButtonTheme: FilledButtonThemeData(style: t.filledButtonTheme.style?.copyWith(padding: bosluk)),
          outlinedButtonTheme: OutlinedButtonThemeData(style: t.outlinedButtonTheme.style?.copyWith(padding: bosluk)),
        ),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final b in children) SizedBox(width: w, child: b)],
        ),
      );
    });
  }
}

enum HapTonu { lacivert, kirmizi, notr, dolu, altin }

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
      HapTonu.dolu => (Renk.kirmiziDolgu, Colors.white),
      HapTonu.altin => (kAltin, const Color(0xFF0B1F3A)),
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
    if (p.length == 1) return L.buyuk(p.first.substring(0, 1));
    return L.buyuk(p.first.substring(0, 1) + p.last.substring(0, 1));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: boyut,
      height: boyut,
      alignment: Alignment.center,
      decoration: BoxDecoration(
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
          const SizedBox(width: 4, height: 18, child: AltinCizgi()),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(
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
