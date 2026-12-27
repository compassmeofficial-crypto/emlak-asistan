import 'package:flutter/material.dart';

import '../ulke.dart';
import '../kentsel_donusum.dart';
import '../l10n.dart';
import '../kesif.dart';
import '../theme.dart';
import '../widgets.dart';
import '../tutar.dart';

/// Kentsel dönüşüm hesaplayıcı: kat karşılığında malik başına düşecek yeni alan ve değer.
class KentselDonusumScreen extends StatefulWidget {
  const KentselDonusumScreen({super.key});

  @override
  State<KentselDonusumScreen> createState() => _KentselDonusumScreenState();
}

class _KentselDonusumScreenState extends State<KentselDonusumScreen> {
  @override
  void initState() {
    super.initState();
    kesifAcildi(context, 'donusum');
  }

  final _arsa = TextEditingController();
  final _emsal = TextEditingController(text: '1,5');
  final _disi = TextEditingController(text: '30');
  final _pay = TextEditingController(text: '50');
  final _daire = TextEditingController();
  final _birim = TextEditingController();
  DonusumSonuc? _r;

  @override
  void dispose() {
    for (final c in [_arsa, _emsal, _disi, _pay, _daire, _birim]) {
      c.dispose();
    }
    super.dispose();
  }

  void _hesapla() {
    final arsa = tutarOku(_arsa.text), emsal = parseNum(_emsal.text), daire = parseNum(_daire.text);
    if (arsa == null || emsal == null || daire == null || daire <= 0) {
      snack(context, L.t('donusum.eksik'));
      return;
    }
    setState(() => _r = donusumHesapla(
          arsa: arsa,
          emsal: emsal,
          emsalDisiYuzde: parseNum(_disi.text) ?? 0,
          malikYuzde: parseNum(_pay.text) ?? 50,
          daireSayisi: daire.round(),
          birimFiyat: tutarOku(_birim.text),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    String m2(double v) => '${L.sayi(v, 0)} m²';
    Widget satir(String k, String v, {bool vurgu = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: vurgu ? null : Renk.soluk))),
            Text(v, style: TextStyle(fontWeight: FontWeight.w800, fontSize: vurgu ? 18 : 14)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(L.t('donusum.baslik'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        textField(_arsa, L.t('donusum.arsa'), suffix: 'm²', para: true),
        textField(_emsal, L.t('donusum.emsal'), number: true),
        textField(_disi, L.t('donusum.emsal_disi'), suffix: '%', number: true),
        textField(_pay, L.t('donusum.malik_payi'), suffix: '%', number: true),
        textField(_daire, L.t('donusum.daire'), keyboard: TextInputType.number),
        textField(_birim, L.t('donusum.birim'), suffix: '${Para.simge}/m²', para: true),
        FilledButton(onPressed: _hesapla, child: Text(L.t('calculators_ek.hesapla'))),
        if (r != null)
          Card(
            margin: const EdgeInsets.only(top: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                satir(L.t('donusum.toplam'), m2(r.toplamInsaat)),
                satir(L.t('donusum.malik_toplam'), m2(r.malikPayi)),
                satir(L.t('donusum.muteahhit'), m2(r.muteahhitPayi)),
                const Divider(),
                satir(L.t('donusum.daire_basi'), m2(r.daireBasi), vurgu: true),
                if (r.daireBasiDeger != null) satir(L.t('donusum.deger'), tl(r.daireBasiDeger!), vurgu: true),
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(L.t('donusum.not'), style: TextStyle(color: Renk.soluk, fontSize: 12)),
        ),
      ]),
    );
  }
}
