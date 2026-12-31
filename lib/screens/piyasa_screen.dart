import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../doviz.dart';
import '../kesif.dart';
import '../faiz.dart';
import '../kfe_yukle.dart';
import '../l10n.dart';
import '../theme.dart';
import '../tufe.dart';
import '../widgets.dart';
import '../tutar.dart';
import 'ana_kart.dart' show YonOku, kurRenkleri, kurEtiketi;
import 'kfe_screen.dart';

/// Araçlar > Piyasa: canlı kur ve altın kartları, yasal kira artışı sınırı, konut kredisi faizi
/// ve konut fiyat trendi. Sekme açıkken kurlar 30 saniyede bir yenilenir.
class PiyasaSekmesi extends StatefulWidget {
  const PiyasaSekmesi({super.key});

  @override
  State<PiyasaSekmesi> createState() => _PiyasaSekmesiState();
}

class _PiyasaSekmesiState extends State<PiyasaSekmesi> {
  Timer? _t;
  final _kira = TextEditingController();
  Tufe? _tufe = Tufe.son;
  FaizNokta? _faiz;

  @override
  void initState() {
    super.initState();
    Doviz.yenile();
    kesifAcildi(context, 'piyasa');
    _t = Timer.periodic(const Duration(seconds: 30), (_) => Doviz.yenile());
    Tufe.yukle().then((v) {
      if (mounted) setState(() => _tufe = v);
    });
    faizYukle().then((v) {
      if (mounted) setState(() => _faiz = v?.son);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _kira.dispose();
    super.dispose();
  }

  /// "2026-11" verisi Aralık 2026'da yenilenen sözleşmelere uygulanır.
  String _uygulamaAyi(String ay) {
    final p = ay.split('-');
    final d = DateTime(int.parse(p[0]), int.parse(p[1]) + 1);
    return DateFormat('LLLL y', L.intlYerel).format(d);
  }

  Widget _baslik(String metin) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(L.buyuk(metin),
            style: TextStyle(fontSize: 12, letterSpacing: 1.6, fontWeight: FontWeight.w700, color: Renk.soluk)),
      );

  @override
  Widget build(BuildContext context) {
    final f = NumberFormat('#,##0.00', L.intlYerel);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      ValueListenableBuilder<int>(
        valueListenable: Doviz.surum,
        builder: (context, _, __) {
          final k = Doviz.kurlar;
          final liste = [for (final b in const ['USD', 'EUR', 'GBP', 'RUB', 'GRAM', 'CEYREK']) if (k[b] != null) b];
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _baslik(L.t('piyasa.canli')),
            if (liste.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(Doviz.internetYok
                    ? '${L.t('doviz.internet_yok')}\n${L.t('doviz.internet_gelince')}'
                    : L.t('doviz.yukleniyor')),
              )
            else
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
                children: [
                  for (final b in liste)
                    _KurKarti(
                      kod: b,
                      deger: f.format(k[b]!),
                      yon: Doviz.yonler[b] ?? 0,
                    ),
                ],
              ),
            const SizedBox(height: 6),
            InkWell(
              onTap: () => openUri(context, Uri.parse(Doviz.kaynakSitesi)),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text('${Doviz.kurTarihi} · ${L.t('piyasa.kaynaga_git')}',
                    style: const TextStyle(color: Color(0xFFB98A2C), fontSize: 11.5)),
              ),
            ),
          ]);
        },
      ),
      _baslik(L.t('piyasa.kira_baslik')),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _tufe == null
              ? Text(L.t('doviz.yukleniyor'))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(L.t('piyasa.kira_sinir', {'ay': _uygulamaAyi(_tufe!.ay)}),
                      style: TextStyle(color: Renk.soluk, fontSize: 13)),
                  Text(L.t('ortak.yuzde', {'n': L.sayi(_tufe!.oran, 2)}),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFFE8604C))),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _kira,
                    inputFormatters: const [TutarBicimi()],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: L.t('calculators_ek.mevcut_aylik_kira'),
                        suffixText: '₺',
                        border: const OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                  ),
                  if ((tutarOku(_kira.text) ?? 0) > 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      L.t('piyasa.yeni_kira', {
                        'tutar': tl(tutarOku(_kira.text)! * (1 + _tufe!.oran / 100)),
                      }),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(L.t('piyasa.kira_not'), style: TextStyle(color: Renk.soluk, fontSize: 11.5)),
                ]),
        ),
      ),
      _baslik(L.t('piyasa.diger')),
      Card(
        margin: EdgeInsets.zero,
        child: Column(children: [
          if (_faiz != null)
            ListTile(
              leading: const Icon(Icons.account_balance_rounded, color: Color(0xFF2F7BEA)),
              title: Text(L.t('piyasa.faiz')),
              subtitle: Text('${fmtDate(_faiz!.tarih)} · TCMB'),
              trailing: Text(L.t('ortak.yuzde', {'n': L.sayi(_faiz!.yillikYuzde, 2)}),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ListTile(
            leading: const Icon(Icons.trending_up_rounded, color: Color(0xFF7B5CE0)),
            title: Text(L.t('tools.konut_fiyat_trendi')),
            subtitle: Text(L.t('tools.tcmb_konut_fiyat_endeksi_turkiye')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KfeScreen())),
          ),
        ]),
      ),
    ]);
  }
}

class _KurKarti extends StatefulWidget {
  const _KurKarti({required this.kod, required this.deger, required this.yon});
  final String kod, deger;
  final int yon;

  @override
  State<_KurKarti> createState() => _KurKartiState();
}

class _KurKartiState extends State<_KurKarti> with SingleTickerProviderStateMixin {
  // Kartın üzerinden birkaç saniyede bir ışık süzülür; kartlar sırayla parlasın diye koda göre gecikir.
  late final AnimationController _isik =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _isik.stop();
    } else if (!_isik.isAnimating) {
      _isik.value = (widget.kod.hashCode % 7) / 7;
      _isik.repeat();
    }
  }

  @override
  void dispose() {
    _isik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kod = widget.kod, deger = widget.deger, yon = widget.yon;
    final r = kurRenkleri[kod] ?? const Color(0xFFD8AE55);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(children: [
        Positioned.fill(child: _icerik(kod, deger, yon, r)),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _isik,
              builder: (context, _) {
                // Işık bandı sürenin ilk %35'inde soldan sağa geçer, kalan sürede bekler.
                final t = (_isik.value / 0.35).clamp(0.0, 1.0);
                if (t >= 1) return const SizedBox.shrink();
                return FractionalTranslation(
                  translation: Offset(-1 + 2.2 * t, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.22), Colors.white.withValues(alpha: 0)],
                        stops: const [0.3, 0.5, 0.7],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _icerik(String kod, String deger, int yon, Color r) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [r.withValues(alpha: 0.30), r.withValues(alpha: 0.08)],
        ),
        border: Border.all(color: r.withValues(alpha: 0.8)),
        boxShadow: [BoxShadow(color: r.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: r, shape: BoxShape.circle),
            child: Text(Doviz.simgeler[kod] ?? 'Au',
                style: const TextStyle(color: Color(0xFF0B1F3A), fontWeight: FontWeight.w900, fontSize: 14)),
          ),
          const SizedBox(width: 8),
          Expanded(
            // Dar ekranda "Gram altın" kesilmesin: yazı sığacak kadar küçülür.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(kurEtiketi(kod), maxLines: 1, style: TextStyle(color: r, fontWeight: FontWeight.w800)),
            ),
          ),
          YonOku(yon, boyut: 30),
        ]),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text('$deger ₺', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }
}
