import '../l10n.dart';
import 'package:flutter/material.dart';

import '../calculators.dart';
import '../widgets.dart';
import 'calculators_ek_screen.dart';

class CalculatorsScreen extends StatelessWidget {
  const CalculatorsScreen({super.key, this.baslangic = 0});

  /// Açılışta seçili sekme (0 Komisyon, 3 Kredi, 4 Tapu masrafı, 5 Alan çevirici).
  final int baslangic;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 8,
      initialIndex: baslangic,
      child: Scaffold(
        appBar: AppBar(
          title: Text(L.t('calculators.hesaplayicilar')),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: L.t('calculators.komisyon')),
              Tab(text: L.t('calculators.kira_getirisi')),
              Tab(text: L.t('calculators.kapora')),
              Tab(text: L.t('calculators.kredi')),
              Tab(text: L.t('calculators.tapu_masrafi')),
              Tab(text: L.t('calculators.alan_cevirici')),
              Tab(text: L.t('calculators.birim_fiyat')),
              Tab(text: L.t('calculators.kira_artisi')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            KomisyonTab(),
            GetiriTab(),
            KaporaTab(),
            KrediTab(),
            TapuTab(),
            AlanTab(),
            BirimFiyatTab(),
            KiraArtisTab(),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard(this.lines);
  final List<MapEntry<String, String>> lines;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [for (final e in lines) KeyValue(e.key, e.value)],
        ),
      ),
    );
  }
}

class KomisyonTab extends StatefulWidget {
  const KomisyonTab({super.key});

  @override
  State<KomisyonTab> createState() => _KomisyonTabState();
}

class _KomisyonTabState extends State<KomisyonTab> {
  final _price = TextEditingController();
  final _rate = TextEditingController(text: '2');
  final _kdv = TextEditingController(text: '20');
  String _sides = '1';
  CommissionResult? _r;

  @override
  void dispose() {
    _price.dispose();
    _rate.dispose();
    _kdv.dispose();
    super.dispose();
  }

  void _calc() {
    final p = parseNum(_price.text);
    final rate = parseNum(_rate.text);
    if (p == null || rate == null) {
      snack(context, L.t('calculators.fiyat_ve_oran_girin'));
      return;
    }
    setState(() => _r = Calc.commission(p, rate,
        kdvPercent: parseNum(_kdv.text) ?? 0, sides: int.parse(_sides)));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        textField(_price, L.t('calculators.satis_kira_bedeli'), suffix: '₺', number: true),
        textField(_rate, L.t('calculators.komisyon_orani'), suffix: '%', number: true),
        textField(_kdv, L.t('calculators.kdv_orani'), suffix: '%', number: true),
        ChipSelect(
          label: L.t('calculators.komisyon_alinan_taraf'),
          options: {'1': L.t('calculators.tek_taraf'), '2': L.t('calculators.iki_taraf')},
          value: _sides,
          onChanged: (v) => setState(() => _sides = v),
        ),
        FilledButton(onPressed: _calc, child: Text(L.t('calculators.hesapla'))),
        if (r != null)
          _ResultCard([
            MapEntry(L.t('calculators.komisyon'), tl(r.net)),
            MapEntry('KDV', tl(r.kdv)),
            MapEntry(L.t('calculators.toplam'), tl(r.total)),
          ]),
        Text(L.t('calculators.kdv_orani_varsayilan_20_dir')),
      ],
    );
  }
}

class GetiriTab extends StatefulWidget {
  const GetiriTab({super.key});

  @override
  State<GetiriTab> createState() => _GetiriTabState();
}

class _GetiriTabState extends State<GetiriTab> {
  final _price = TextEditingController();
  final _rent = TextEditingController();
  final _expense = TextEditingController(text: '0');
  YieldResult? _r;

  @override
  void dispose() {
    _price.dispose();
    _rent.dispose();
    _expense.dispose();
    super.dispose();
  }

  void _calc() {
    final p = parseNum(_price.text);
    final rent = parseNum(_rent.text);
    if (p == null || rent == null) {
      snack(context, L.t('calculators.fiyat_ve_aylik_kira_girin'));
      return;
    }
    setState(() => _r =
        Calc.rentalYield(p, rent, monthlyExpense: parseNum(_expense.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        textField(_price, L.t('calculators.mulk_fiyati'), suffix: '₺', number: true),
        textField(_rent, L.t('calculators.aylik_kira'), suffix: '₺', number: true),
        textField(_expense, L.t('calculators.aylik_gider_aidat_vergi'), suffix: '₺', number: true),
        FilledButton(onPressed: _calc, child: Text(L.t('calculators.hesapla'))),
        if (r != null)
          _ResultCard([
            MapEntry(L.t('calculators.brut_getiri'), L.t('calculators.yillik_yuzde', {'n': r.grossPercent.toStringAsFixed(2)})),
            MapEntry(L.t('calculators.net_getiri'), L.t('calculators.yillik_yuzde', {'n': r.netPercent.toStringAsFixed(2)})),
            MapEntry(
                L.t('calculators.geri_donus'),
                r.paybackYears == null
                    ? L.t('calculators.hesaplanamadi')
                    : L.t('calculators.n_yil', {'n': r.paybackYears!.toStringAsFixed(1)})),
          ]),
      ],
    );
  }
}

class KaporaTab extends StatefulWidget {
  const KaporaTab({super.key});

  @override
  State<KaporaTab> createState() => _KaporaTabState();
}

class _KaporaTabState extends State<KaporaTab> {
  final _price = TextEditingController();
  final _deposit = TextEditingController();
  final _penalty = TextEditingController(text: '0');
  DepositResult? _r;

  @override
  void dispose() {
    _price.dispose();
    _deposit.dispose();
    _penalty.dispose();
    super.dispose();
  }

  void _calc() {
    final p = parseNum(_price.text);
    final d = parseNum(_deposit.text);
    if (p == null || d == null) {
      snack(context, L.t('calculators.fiyat_ve_kapora_girin'));
      return;
    }
    setState(() => _r = Calc.depositSettlement(p, d,
        cancelPenaltyPercent: parseNum(_penalty.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        textField(_price, L.t('calculators.satis_bedeli'), suffix: '₺', number: true),
        textField(_deposit, L.t('calculators.alinan_kapora'), suffix: '₺', number: true),
        textField(_penalty, L.t('calculators.cayma_halinde_kesinti'), suffix: '%', number: true),
        FilledButton(onPressed: _calc, child: Text(L.t('calculators.hesapla'))),
        if (r != null)
          _ResultCard([
            MapEntry(L.t('calculators.kalan_bedel'), tl(r.remaining)),
            MapEntry(L.t('calculators.cayma_halinde_iade'), tl(r.refund)),
          ]),
        Text(L.t('calculators.kesinti_orani_taraflar_arasindaki_')),
      ],
    );
  }
}
