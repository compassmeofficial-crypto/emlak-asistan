import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../fiyat_konum.dart';
import '../kfe.dart';
import '../kfe_yukle.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'fiyat_konum_karti.dart';
import 'portfolio_screen.dart' show MulkDetailScreen;

const _aylar = [
  'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'
];

String _donem(KfeNokta n) => '${_aylar[n.ay - 1]} ${n.yil}';
String _yuzde(double? d) =>
    d == null ? '-' : '${d >= 0 ? '+' : ''}${d.toStringAsFixed(1).replaceAll('.', ',')}%';

/// Konut fiyat trendi: TCMB Konut Fiyat Endeksi (KFE).
class KfeScreen extends StatefulWidget {
  const KfeScreen({super.key});

  @override
  State<KfeScreen> createState() => _KfeScreenState();
}

class _KfeScreenState extends State<KfeScreen> {
  late final Future<KfeVeri> _veri = kfeYukle();
  String _kod = 'TP.KFE.TR';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Konut fiyat trendi')),
      body: FutureBuilder<KfeVeri>(
        future: _veri,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Veri okunamadı.', textAlign: TextAlign.center),
            ));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final v = snap.data!;
          final secili = v.seri(_kod) ?? v.turkiye;
          final bolgeler = v.bolgelerDegisimeGore(12);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Kart(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(secili.gorunenAd,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(secili.son!.deger.toStringAsFixed(2).replaceAll('.', ','),
                        style: Yazi.fiyat.copyWith(fontSize: 34)),
                    Text('${_donem(secili.son!)} · TCMB endeks değeri',
                        style: const TextStyle(color: Renk.soluk, fontSize: 12)),
                    const SizedBox(height: 12),
                    Row(children: [
                      _Degisim('Aylık', secili.degisim(1)),
                      _Degisim('3 aylık', secili.degisim(3)),
                      _Degisim('Yıllık', secili.degisim(12)),
                    ]),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 150,
                      child: CustomPaint(
                          size: Size.infinite,
                          painter: _Cizgi(secili.noktalar
                              .skip(secili.noktalar.length > 72
                                  ? secili.noktalar.length - 72
                                  : 0)
                              .toList())),
                    ),
                    const SizedBox(height: 4),
                    const Text('Son 6 yıl, aylık',
                        style: TextStyle(color: Renk.soluk, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Bolum('Bölge seç'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in [v.turkiye, ...v.seriler.where((s) => s.kod != v.turkiye.kod)])
                  ChoiceChip(
                    label: Text(_kisa(s.gorunenAd)),
                    selected: s.kod == secili.kod,
                    onSelected: (_) => setState(() => _kod = s.kod),
                  ),
              ]),
              const SizedBox(height: 16),
              const Bolum('Yıllık artışa göre bölgeler'),
              Kart(
                child: Column(children: [
                  for (final s in bolgeler)
                    InkWell(
                      onTap: () => setState(() => _kod = s.kod),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Expanded(
                              child: Text(_kisa(s.gorunenAd),
                                  maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Text(_yuzde(s.degisim(12)),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Renk.lacivert)),
                        ]),
                      ),
                    ),
                ]),
              ),
              const Bolum('Portföyün fiyat konumu'),
              _PortfoyKiyas(v),
              const SizedBox(height: 12),
              Text(
                'Kaynak: TCMB Konut Fiyat Endeksi (EVDS). Veri ${v.cekilme} tarihinde alındı; '
                'TCMB yalnızca veri sağlayıcıdır, yorumlar ve hesaplamalar uygulamaya aittir. '
                'Değerler nominal (TL) olup enflasyondan arındırılmamıştır. '
                'Geçmiş değişim gelecek için tahmin değildir; yatırım danışmanlığı veya ekspertiz değildir.',
                style: const TextStyle(color: Renk.soluk, fontSize: 11, height: 1.4),
              ),
            ],
          );
        },
      ),
    );
  }

  String _kisa(String ad) {
    final i = ad.indexOf(',');
    return i > 0 ? '${ad.substring(0, i)} +' : ad;
  }
}

class _Degisim extends StatelessWidget {
  const _Degisim(this.etiket, this.deger);
  final String etiket;
  final double? deger;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(etiket, style: const TextStyle(color: Renk.soluk, fontSize: 12)),
          Text(_yuzde(deger),
              style: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 16, color: Renk.lacivert)),
        ]),
      );
}

class _Cizgi extends CustomPainter {
  _Cizgi(this.n);
  final List<KfeNokta> n;

  @override
  void paint(Canvas c, Size s) {
    if (n.length < 2) return;
    var lo = n.first.deger, hi = n.first.deger;
    for (final p in n) {
      if (p.deger < lo) lo = p.deger;
      if (p.deger > hi) hi = p.deger;
    }
    final izgara = Paint()..color = Renk.cizgi..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = s.height * i / 3;
      c.drawLine(Offset(0, y), Offset(s.width, y), izgara);
    }
    final yol = Path();
    for (var i = 0; i < n.length; i++) {
      final x = s.width * i / (n.length - 1);
      final y = s.height * (1 - (n[i].deger - lo) / (hi - lo));
      i == 0 ? yol.moveTo(x, y) : yol.lineTo(x, y);
    }
    c.drawPath(
        yol,
        Paint()
          ..color = Renk.lacivert
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round);
    final son = Offset(s.width, s.height * (1 - (n.last.deger - lo) / (hi - lo)));
    c.drawCircle(son, 4, Paint()..color = Renk.kirmizi);
  }

  @override
  bool shouldRepaint(covariant _Cizgi o) => o.n != n;
}

/// Aktif ilanların, bölge emsallerine göre fiyat konumu.
class _PortfoyKiyas extends StatelessWidget {
  const _PortfoyKiyas(this.v);
  final KfeVeri v;

  @override
  Widget build(BuildContext context) {
    final mulkler = context.watch<AppState>().mulkler;
    final satirlar = <({Mulk m, FiyatKonum k})>[
      for (final m in mulkler.where((m) => !m.kapandi && m.durum == 'aktif'))
        (m: m, k: hesapla(m, mulkler, v)),
    ];
    // Sapması hesaplananlar büyükten küçüğe; hesaplanamayanlar sonda.
    satirlar.sort((a, b) {
      if (a.k.sapma == null && b.k.sapma == null) return 0;
      if (a.k.sapma == null) return 1;
      if (b.k.sapma == null) return -1;
      return b.k.sapma!.compareTo(a.k.sapma!);
    });
    if (satirlar.isEmpty) {
      return const Text('Aktif ilan yok.', style: TextStyle(color: Renk.soluk));
    }
    return Column(children: [
      for (final r in satirlar)
        Kart(
          margin: const EdgeInsets.only(bottom: 8),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => MulkDetailScreen(id: r.m.id!))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(r.m.baslik,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              if (r.k.sapma != null)
                Text(_yuzde(r.k.sapma! * 100),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Renk.lacivert)),
            ]),
            const SizedBox(height: 2),
            Text(
                r.k.seviye != null
                    ? '${seviyeAdi(r.k.seviye!)} · ${r.k.emsalSayisi} emsal · ${r.k.bolgeAdi}'
                    : (r.k.neden ?? ''),
                style: const TextStyle(color: Renk.soluk, fontSize: 12, height: 1.3)),
            if (r.k.sapma != null) KonumSkalasi(r.k.sapma!),
          ]),
        ),
    ]);
  }
}
