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
          title: const Text('Hesaplayıcılar'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Komisyon'),
              Tab(text: 'Kira getirisi'),
              Tab(text: 'Kapora'),
              Tab(text: 'Kredi'),
              Tab(text: 'Tapu masrafı'),
              Tab(text: 'Alan çevirici'),
              Tab(text: 'Birim fiyat'),
              Tab(text: 'Kira artışı'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _CommissionTab(),
            _YieldTab(),
            _DepositTab(),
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

class _CommissionTab extends StatefulWidget {
  const _CommissionTab();

  @override
  State<_CommissionTab> createState() => _CommissionTabState();
}

class _CommissionTabState extends State<_CommissionTab> {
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
      snack(context, 'Fiyat ve oran girin.');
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
        textField(_price, 'Satış / kira bedeli', suffix: '₺', number: true),
        textField(_rate, 'Komisyon oranı', suffix: '%', number: true),
        textField(_kdv, 'KDV oranı', suffix: '%', number: true),
        ChipSelect(
          label: 'Komisyon alınan taraf',
          options: const {'1': 'Tek taraf', '2': 'İki taraf'},
          value: _sides,
          onChanged: (v) => setState(() => _sides = v),
        ),
        FilledButton(onPressed: _calc, child: const Text('Hesapla')),
        if (r != null)
          _ResultCard([
            MapEntry('Komisyon', tl(r.net)),
            MapEntry('KDV', tl(r.kdv)),
            MapEntry('Toplam', tl(r.total)),
          ]),
        const Text('KDV oranı varsayılan %20\'dir; güncel oranı doğrulayın.'),
      ],
    );
  }
}

class _YieldTab extends StatefulWidget {
  const _YieldTab();

  @override
  State<_YieldTab> createState() => _YieldTabState();
}

class _YieldTabState extends State<_YieldTab> {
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
      snack(context, 'Fiyat ve aylık kira girin.');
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
        textField(_price, 'Mülk fiyatı', suffix: '₺', number: true),
        textField(_rent, 'Aylık kira', suffix: '₺', number: true),
        textField(_expense, 'Aylık gider (aidat, vergi...)', suffix: '₺', number: true),
        FilledButton(onPressed: _calc, child: const Text('Hesapla')),
        if (r != null)
          _ResultCard([
            MapEntry('Brüt getiri', '%${r.grossPercent.toStringAsFixed(2)} / yıl'),
            MapEntry('Net getiri', '%${r.netPercent.toStringAsFixed(2)} / yıl'),
            MapEntry(
                'Geri dönüş',
                r.paybackYears == null
                    ? 'Hesaplanamadı'
                    : '${r.paybackYears!.toStringAsFixed(1)} yıl'),
          ]),
      ],
    );
  }
}

class _DepositTab extends StatefulWidget {
  const _DepositTab();

  @override
  State<_DepositTab> createState() => _DepositTabState();
}

class _DepositTabState extends State<_DepositTab> {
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
      snack(context, 'Fiyat ve kapora girin.');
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
        textField(_price, 'Satış bedeli', suffix: '₺', number: true),
        textField(_deposit, 'Alınan kapora', suffix: '₺', number: true),
        textField(_penalty, 'Cayma halinde kesinti', suffix: '%', number: true),
        FilledButton(onPressed: _calc, child: const Text('Hesapla')),
        if (r != null)
          _ResultCard([
            MapEntry('Kalan bedel', tl(r.remaining)),
            MapEntry('Cayma halinde iade', tl(r.refund)),
          ]),
        const Text('Kesinti oranı taraflar arasındaki sözleşmeye bağlıdır; '
            'bu hesap hukuki tavsiye değildir.'),
      ],
    );
  }
}
