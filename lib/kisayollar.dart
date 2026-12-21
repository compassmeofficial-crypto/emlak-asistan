import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'arac_kaydi.dart';
import 'l10n.dart';
import 'theme.dart';
import 'ui.dart';

/// Bugün ekranındaki kısayol ızgarası: kullanıcının seçtiği en fazla 8 araç renkli kutucuklarda.
class KisayolIzgarasi extends StatelessWidget {
  const KisayolIzgarasi({super.key});

  Future<void> _duzenle(BuildContext context, AppState s) async {
    final secili = [...kisayollar(s)];
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, yenile) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(L.t('kisayol.sec_baslik', {'n': enCokKisayol}),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 6),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final a in araclar)
                    CheckboxListTile(
                      value: secili.contains(a.id),
                      secondary: Icon(a.ikon, color: a.renk),
                      title: Text(a.ad),
                      onChanged: (v) => yenile(() {
                        if (v == true && secili.length < enCokKisayol) {
                          secili.add(a.id);
                        } else if (v == false) {
                          secili.remove(a.id);
                        }
                      }),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
    await s.setAyar('kisayollar', secili.join(','));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final l = [for (final id in kisayollar(s)) aracBul(id)!];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Bolum(L.t('kisayol.baslik'))),
        TextButton.icon(
          onPressed: () => _duzenle(context, s),
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: Text(L.t('kisayol.duzenle')),
        ),
      ]),
      if (l.isNotEmpty)
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 3 * 10) / 4;
          return Wrap(spacing: 10, runSpacing: 12, children: [
            for (final a in l)
              SizedBox(width: w, child: _Kutucuk(arac: a, onTap: () => a.ac(context, s))),
          ]);
        }),
    ]);
  }
}

class _Kutucuk extends StatefulWidget {
  const _Kutucuk({required this.arac, required this.onTap});
  final Arac arac;
  final VoidCallback onTap;

  @override
  State<_Kutucuk> createState() => _KutucukState();
}

class _KutucukState extends State<_Kutucuk> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.arac.renk;
    return GestureDetector(
      onTapDown: (_) => setState(() => _basili = true),
      onTapCancel: () => setState(() => _basili = false),
      onTapUp: (_) => setState(() => _basili = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _basili ? 0.92 : 1,
        duration: const Duration(milliseconds: 120),
        child: Column(children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(r, Colors.white, 0.28)!, r],
                ),
                border: Border.all(color: kAltin.withValues(alpha: _basili ? 1 : 0.45), width: 1.4),
                boxShadow: [BoxShadow(color: r.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: Icon(widget.arac.ikon, color: Colors.white, size: 28),
            ),
          ),
          const SizedBox(height: 6),
          Text(widget.arac.ad,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, height: 1.15, fontWeight: FontWeight.w600, color: Renk.lacivert)),
        ]),
      ),
    );
  }
}
