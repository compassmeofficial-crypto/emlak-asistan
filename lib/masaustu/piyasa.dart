import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../doviz.dart';
import '../faiz.dart';
import '../kesif.dart';
import '../kfe.dart';
import '../kfe_yukle.dart';
import '../l10n.dart';
import '../screens/ana_kart.dart' show kurRenkleri, kurEtiketi;
import '../screens/kfe_screen.dart';
import '../tufe.dart';
import '../widgets.dart';
import 'ortak.dart';

/// Oturum boyunca görülen kurlar (kartlardaki küçük çizgi için).
final _gecmis = <String, List<double>>{};

void _kurlariKaydet() {
  for (final e in Doviz.kurlar.entries) {
    final l = _gecmis.putIfAbsent(e.key, () => []);
    if (l.isEmpty || l.last != e.value) l.add(e.value);
    if (l.length > 40) l.removeAt(0);
  }
}

/// Masaüstü piyasa: canlı kurlar, konut fiyat endeksi, kira artış sınırı, kredi faizi.
class MPiyasa extends StatefulWidget {
  const MPiyasa({super.key});
  @override
  State<MPiyasa> createState() => _MPiyasaState();
}

class _MPiyasaState extends State<MPiyasa> {
  Timer? _t;
  late final Future<KfeVeri> _kfe = kfeYukle();
  late final Future<FaizVeri?> _faiz = faizYukle();
  late final Future<Tufe?> _tufe = Tufe.yukle();
  final _iller = <String>['İstanbul', 'Ankara', 'İzmir'];
  final _kira = TextEditingController();

  @override
  void initState() {
    super.initState();
    kesifAcildi(context, 'piyasa');
    kesifAcildi(context, 'kfe');
    _kurlariKaydet();
    Doviz.surum.addListener(_kurlariKaydet);
    if (Doviz.kurlar.isEmpty) Doviz.yenile();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => Doviz.yenile());
  }

  @override
  void dispose() {
    _t?.cancel();
    Doviz.surum.removeListener(_kurlariKaydet);
    _kira.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: Doviz.surum,
          builder:
              (context, _, __) => SayfaBasligi(
                L.t('piyasa.sekme'),
                alt: L.t('masaustu.piyasa_alt'),
                sag: [
                  Text(
                    L.t('masaustu.kur_yenileme', {
                      'saat': Doviz.anlikZaman == null ? '—' : DateFormat.Hms(L.intlYerel).format(Doviz.anlikZaman!),
                    }),
                    style: const TextStyle(color: MR.altin, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  CizgiDugme(
                    L.t('masaustu.kaynak_sitesi'),
                    onTap: () => openUri(context, Uri.parse(Doviz.kaynakSitesi)),
                  ),
                ],
              ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 124,
          child: ValueListenableBuilder<int>(
            valueListenable: Doviz.surum,
            builder:
                (context, _, __) => Row(
                  children: [
                    for (final k in const ['USD', 'EUR', 'GBP', 'RUB', 'GRAM', 'CEYREK']) ...[
                      if (k != 'USD') const SizedBox(width: 12),
                      Expanded(child: _KurKarti(kod: k)),
                    ],
                  ],
                ),
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _endeksPaneli()),
              const SizedBox(width: 14),
              SizedBox(
                width: 440,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _kiraPaneli(),
                    const SizedBox(height: 14),
                    _faizPaneli(),
                    const SizedBox(height: 14),
                    Expanded(child: _bolgePaneli()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _seriRenk = [
    MR.altin,
    MR.mavi,
    Color(0xFF34D399),
    Color(0xFFF472B6),
    Color(0xFFA78BFA),
    Color(0xFFFB923C),
  ];

  Widget _endeksPaneli() => Panel(
    padding: const EdgeInsets.all(16),
    child: FutureBuilder<KfeVeri>(
      future: _kfe,
      builder: (context, snap) {
        final v = snap.data;
        if (v == null) return const Center(child: CircularProgressIndicator(color: MR.altin));
        final seriler = <KfeSeri>[
          v.turkiye,
          for (final il in _iller)
            if (v.ilSerisi(il) case final s?) s,
        ];
        final ana = v.turkiye.noktalar;
        final son13 = ana.length > 13 ? ana.sublist(ana.length - 13) : ana;
        final etiketler = [for (final n in son13) '${ayKisa(n.ay)} ${n.yil % 100}'];
        CizgiSeri seri(KfeSeri s, int i, String ad) {
          final taban = s.degerAy(son13.first.yil, son13.first.ay);
          return CizgiSeri(
            ad,
            [
              for (final n in son13) taban == null ? null : (s.degerAy(n.yil, n.ay) ?? double.nan) / taban * 100,
            ].map((e) => e == null || e.isNaN ? null : e).toList(),
            _seriRenk[i % _seriRenk.length],
            kalin: i == 0,
          );
        }

        final ciz = [
          for (var i = 0; i < seriler.length; i++) seri(seriler[i], i, i == 0 ? seriler[i].gorunenAd : _iller[i - 1]),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  L.t('masaustu.konut_endeksi'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: SolukYazi(
                    L.t('masaustu.endeks_taban', {'ay': etiketler.isEmpty ? '' : etiketler.first}),
                    boyut: 12,
                  ),
                ),
                const Spacer(),
                if (_iller.length < 5)
                  Cip(
                    L.t('masaustu.il_ekle'),
                    onTap: () async {
                      final il = await _ilSec(context, v);
                      if (il != null && !_iller.contains(il)) setState(() => _iller.add(il));
                    },
                  ),
                const SizedBox(width: 8),
                Cip(L.t('masaustu.ayrinti'), secili: true, onTap: () => masaustuAc(context, const KfeScreen())),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (var i = 0; i < ciz.length; i++)
                  InkWell(
                    onTap: i == 0 ? null : () => setState(() => _iller.removeAt(i - 1)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 14, height: 3, color: ciz[i].renk),
                        const SizedBox(width: 6),
                        Text(ciz[i].ad, style: const TextStyle(color: MR.ikincil, fontSize: 12.5)),
                        const SizedBox(width: 4),
                        Text(
                          _yuzde(ciz[i].degerler.lastOrNull),
                          style: TextStyle(color: ciz[i].renk, fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        if (i > 0) const Icon(Icons.close_rounded, size: 13, color: MR.etiket),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(child: CizgiGrafik(seriler: ciz, etiketler: etiketler)),
          ],
        );
      },
    ),
  );

  String _yuzde(double? endeks) {
    if (endeks == null) return '';
    final d = endeks - 100;
    return '${d >= 0 ? '+' : ''}%${L.sayi(d, 0)}';
  }

  Future<String?> _ilSec(BuildContext context, KfeVeri v) => showDialog<String>(
    context: context,
    builder:
        (ctx) => SimpleDialog(
          title: Text(L.t('masaustu.il_ekle')),
          children: [
            SizedBox(
              width: 360,
              height: 460,
              child: ListView(
                children: [for (final il in v.tumIller) ListTile(title: Text(il), onTap: () => Navigator.pop(ctx, il))],
              ),
            ),
          ],
        ),
  );

  Widget _kiraPaneli() => Panel(
    padding: const EdgeInsets.all(16),
    child: FutureBuilder<Tufe?>(
      future: _tufe,
      builder: (context, snap) {
        final t = snap.data;
        final kira = parseNum(_kira.text) ?? 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelBaslik(
              L.t('masaustu.kira_siniri'),
              altBosluk: 4,
              sag: t == null ? null : SolukYazi(L.t('masaustu.tufe_ay', {'ay': t.ay})),
            ),
            Text(
              t == null ? '—' : '%${L.sayi(t.oran, 2)}',
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: MR.kirmizi),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SolukYazi(L.t('masaustu.mevcut_kira'), boyut: 13, renk: MR.ikincil),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _kira,
                    style: const TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: girisSusu(ipucu: '0', sonEk: '₺'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0x26FB7185), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(child: Text(L.t('masaustu.yeni_kira_en_fazla'), style: const TextStyle(color: MR.ikincil))),
                  Text(
                    t == null || kira <= 0 ? '—' : tl(kira * (1 + t.oran / 100)),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _faizPaneli() => Panel(
    padding: const EdgeInsets.all(16),
    child: FutureBuilder<FaizVeri?>(
      future: _faiz,
      builder: (context, snap) {
        final f = snap.data;
        final son = f?.son;
        final once = f?.oncesi(1);
        final fark = son != null && once != null ? son.aylikYaklasik - once.aylikYaklasik : null;
        double? taksit;
        if (son != null) {
          final r = son.aylikYaklasik / 100;
          taksit = 5000000 * r / (1 - math.pow(1 + r, -120));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelBaslik(L.t('masaustu.konut_faizi'), altBosluk: 4, sag: SolukYazi(L.t('masaustu.tcmb_haftalik'))),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  son == null ? '—' : '%${L.sayi(son.aylikYaklasik, 2)}',
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Color(0xFF93C5FD)),
                ),
                const SizedBox(width: 8),
                if (son != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: SolukYazi(
                      L.t('masaustu.aylik_yillik', {'y': L.sayi(son.yillikYuzde, 1)}),
                      renk: MR.ikincil,
                      boyut: 12.5,
                    ),
                  ),
                const Spacer(),
                if (fark != null && fark.abs() >= 0.005)
                  Text(
                    '${fark < 0 ? '▼' : '▲'} ${L.sayi(fark.abs(), 2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: fark < 0 ? MR.yesil : MR.kirmizi,
                    ),
                  ),
              ],
            ),
            if (taksit != null) SolukYazi(L.t('masaustu.ornek_taksit', {'t': tl(taksit)}), boyut: 12),
          ],
        );
      },
    ),
  );

  Widget _bolgePaneli() => Panel(
    padding: const EdgeInsets.all(16),
    child: FutureBuilder<KfeVeri>(
      future: _kfe,
      builder: (context, snap) {
        final v = snap.data;
        final l = v?.bolgelerDegisimeGore(12) ?? const <KfeSeri>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelBaslik(L.t('masaustu.bolge_artis'), altBosluk: 8, sag: SolukYazi(L.t('masaustu.son_12_ay'))),
            Expanded(
              child: ListView(
                children: [
                  for (final s in l)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.gorunenAd,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: MR.ikincil, fontSize: 13),
                            ),
                          ),
                          Text(
                            '+%${L.sayi(s.degisim(12)!, 0)}',
                            style: const TextStyle(color: MR.yesil, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SolukYazi(L.t('masaustu.piyasa_kaynak'), boyut: 11.5),
          ],
        );
      },
    ),
  );
}

class _KurKarti extends StatelessWidget {
  const _KurKarti({required this.kod});
  final String kod;

  @override
  Widget build(BuildContext context) {
    final renk = kurRenkleri[kod] ?? MR.altin;
    final v = Doviz.kurlar[kod];
    final once = Doviz.oncekiKurlar[kod];
    final yon = Doviz.yonler[kod] ?? 0;
    final fark = v != null && once != null ? v - once : null;
    final altin = kod == 'GRAM' || kod == 'CEYREK';
    final simge = altin ? 'Au' : (Doviz.simgeler[kod] ?? kod);
    final ad = altin ? kurEtiketi(kod) : kod;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(renk.withValues(alpha: 0.18), const Color(0xFF0F2444)), const Color(0xFF0B1C36)],
        ),
        border: Border.all(color: renk.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: renk,
                child: Text(
                  simge,
                  style: const TextStyle(color: MR.lacivert, fontWeight: FontWeight.w900, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: renk, fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ),
              if (yon != 0)
                Icon(
                  yon > 0 ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                  color: yon > 0 ? MR.yesil : MR.kirmizi,
                  size: 30,
                ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v == null ? '—' : '${L.sayi(v, v >= 100 ? 0 : 2)} ₺',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white),
            ),
          ),
          const Spacer(),
          Kivrim(_gecmis[kod] ?? const [], renk: renk, yukseklik: 18),
          if (fark != null && fark != 0)
            Text(
              '${fark > 0 ? '+' : '−'}${L.sayi(fark.abs(), v! >= 100 ? 0 : 2)}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fark > 0 ? MR.yesil : MR.kirmizi),
            ),
        ],
      ),
    );
  }
}
