import '../ulke.dart';
import '../l10n.dart';
import '../theme.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tufe.dart';

import '../calculators_ek.dart';
import '../faiz.dart';
import '../kfe_yukle.dart';
import '../widgets.dart';
import '../tutar.dart';

class _Sonuc extends StatelessWidget {
  const _Sonuc(this.satirlar);
  final List<MapEntry<String, String>> satirlar;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [for (final e in satirlar) KeyValue(e.key, e.value)]),
        ),
      );
}

Widget _not(String metin) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(metin, style: TextStyle(fontSize: 12.5, color: Renk.soluk, height: 1.4)),
    );

/// Konut kredisi taksit hesabı. Faiz oranı her zaman kullanıcı tarafından değiştirilebilir;
/// TCMB oranı yalnızca başlangıç önerisidir.
class KrediTab extends StatefulWidget {
  const KrediTab({super.key});
  @override
  State<KrediTab> createState() => _KrediTabState();
}

class _KrediTabState extends State<KrediTab> {
  final _tutar = TextEditingController();
  final _faiz = TextEditingController();
  final _vade = TextEditingController(text: '120');
  FaizNokta? _tcmb;
  bool _yillik = true; // oran kutusu yıllık bileşik mi, aylık mı
  bool _kullaniciDokundu = false;
  KrediSonuc? _r;
  double? _kullanilanAylik;
  final _kaydir = ScrollController();

  @override
  void initState() {
    super.initState();
    faizYukle().then((v) {
      final son = v?.son;
      if (!mounted || son == null) return;
      setState(() {
        _tcmb = son;
        // Kullanıcı bir şey yazmadıysa referansı başlangıç değeri olarak koy.
        if (!_kullaniciDokundu && _faiz.text.trim().isEmpty) {
          _faiz.text = _bicim(son.yillikYuzde);
        }
      });
    });
  }

  @override
  void dispose() {
    _tutar.dispose();
    _faiz.dispose();
    _vade.dispose();
    _kaydir.dispose();
    super.dispose();
  }

  static String _bicim(double v) => L.sayi(v, 2);

  /// Kutudaki orana göre eşdeğer aylık oran (yüzde).
  double? _aylikOran() {
    final f = parseNum(_faiz.text);
    if (f == null) return null;
    return _yillik ? CalcEk.yillikdenAylik(f) : f;
  }

  void _turDegistir(bool yillik) {
    if (yillik == _yillik) return;
    final f = parseNum(_faiz.text);
    setState(() {
      if (f != null) {
        _faiz.text = _bicim(yillik ? CalcEk.aylikdanYillik(f) : CalcEk.yillikdenAylik(f));
      }
      _yillik = yillik;
      _r = null;
    });
  }

  void _adim(double d) {
    final f = parseNum(_faiz.text) ?? 0;
    final y = (f + d).clamp(0, 500).toDouble();
    setState(() {
      _kullaniciDokundu = true;
      _faiz.text = _bicim(y);
      _r = null;
    });
  }

  void _tcmbKullan() {
    final t = _tcmb;
    if (t == null) return;
    setState(() {
      _kullaniciDokundu = true;
      _faiz.text = _bicim(_yillik ? t.yillikYuzde : t.aylikYaklasik);
      _r = null;
    });
  }

  void _hesapla() {
    final t = tutarOku(_tutar.text);
    final a = _aylikOran();
    final v = parseNum(_vade.text);
    if (t == null || a == null || v == null || v < 1) {
      snack(context, L.t('calculators_ek.kredi_tutari_faiz_orani_ve'));
      return;
    }
    setState(() {
      _kullanilanAylik = a;
      _r = CalcEk.kredi(t, a, v.round());
    });
    // Sonuç ekranın altında kalabilir; kullanıcıya göster.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_kaydir.hasClients) return;
      _kaydir.animateTo(_kaydir.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final t = _tcmb;
    final aylik = _aylikOran();
    final tutar = tutarOku(_tutar.text);
    final vade = parseNum(_vade.text);
    return ListView(controller: _kaydir, padding: const EdgeInsets.all(16), children: [
      if (t != null)
        Card(
          color: Renk.lacivertAcik,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Text(
                    L.t('calculators_ek.tcmb_referans', {'tarih': fmtDate(t.tarih), 'yillik': _bicim(t.yillikYuzde), 'aylik': _bicim(t.aylikYaklasik)}),
                    style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ),
              TextButton(onPressed: _tcmbKullan, child: Text(Ulke.ispanya ? 'IRPH' : 'TCMB')),
            ]),
          ),
        ),
      textField(_tutar, L.t('calculators_ek.kredi_tutari'), suffix: Para.simge, para: true),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: true, label: Text(L.t('calculators_ek.yillik_oran'))),
            ButtonSegment(value: false, label: Text(L.t('calculators_ek.aylik_oran'))),
          ],
          selected: {_yillik},
          onSelectionChanged: (s) => _turDegistir(s.first),
        ),
      ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton.outlined(
          tooltip: L.t('calculators_ek.orani_0_25_puan_azalt'),
          onPressed: () => _adim(-0.25),
          icon: const Icon(Icons.remove),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: textField(_faiz, _yillik ? L.t('calculators_ek.yillik_faiz_orani') : L.t('calculators_ek.aylik_faiz_orani'), suffix: '%', number: true,
              onChanged: (_) => setState(() {
                    _kullaniciDokundu = true;
                    _r = null;
                  })),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: L.t('calculators_ek.orani_0_25_puan_artir'),
          onPressed: () => _adim(0.25),
          icon: const Icon(Icons.add),
        ),
      ]),
      if (aylik != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
              _yillik
                  ? L.t('calculators_ek.esdeger_aylik', {'n': L.sayi(aylik, 3)})
                  : L.t('calculators_ek.esdeger_yillik', {'n': _bicim(CalcEk.aylikdanYillik(aylik))}),
              style: TextStyle(fontSize: 12.5, color: Renk.soluk)),
        ),
      Wrap(spacing: 8, children: [
        for (final ay in const [60, 84, 120, 180, 240])
          ChoiceChip(
            label: Text(L.t('calculators_ek.n_ay', {'n': ay})),
            selected: vade != null && vade.round() == ay,
            onSelected: (_) => setState(() {
              _vade.text = '$ay';
              _r = null;
            }),
          ),
      ]),
      const SizedBox(height: 8),
      textField(_vade, L.t('calculators_ek.vade'), suffix: 'ay', number: true),
      FilledButton(onPressed: _hesapla, child: Text(L.t('calculators_ek.hesapla'))),
      if (r != null && _kullanilanAylik != null) ...[
        _Sonuc([
          MapEntry(L.t('calculators_ek.aylik_taksit'), tl(r.taksit)),
          MapEntry(L.t('calculators_ek.toplam_geri_odeme'), tl(r.toplamOdeme)),
          MapEntry(L.t('calculators_ek.toplam_faiz'), tl(r.toplamFaiz)),
        ]),
        if (tutar != null && vade != null)
          _Duyarlilik(tutar: tutar, vade: vade.round(), aylik: _kullanilanAylik!, yillik: _yillik),
      ],
      _not(L.t('calculators_ek.esit_taksitli_anuite_hesaptir_dosy')),
    ]);
  }
}

/// Oran 1 puan düşse/yükselse taksit nasıl değişir.
class _Duyarlilik extends StatelessWidget {
  const _Duyarlilik({required this.tutar, required this.vade, required this.aylik, required this.yillik});
  final double tutar;
  final int vade;
  final double aylik;
  final bool yillik;

  @override
  Widget build(BuildContext context) {
    // Yıllık kutuda ±1 puan yıllık orana uygulanır; aylık kutuda ±0,1 puan aylığa.
    final yilOran = CalcEk.aylikdanYillik(aylik);
    final dusuk = yillik ? CalcEk.yillikdenAylik(math.max(0.0, yilOran - 1)) : math.max(0.0, aylik - 0.1);
    final yuksek = yillik ? CalcEk.yillikdenAylik(yilOran + 1) : aylik + 0.1;
    final etiket = yillik ? L.t('calculators_ek.1_puan') : L.t('calculators_ek.0_1_puan');
    final t0 = CalcEk.kredi(tutar, dusuk, vade).taksit;
    final t1 = CalcEk.kredi(tutar, yuksek, vade).taksit;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(L.t('calculators_ek.oran_degisirse'), style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          KeyValue(L.t('calculators_ek.oran_duserse', {'etiket': etiket}), tl(t0)),
          KeyValue(L.t('calculators_ek.oran_artarsa', {'etiket': etiket}), tl(t1)),
        ]),
      ),
    );
  }
}

/// Tapu harcı ve alım-satım masrafı.
class TapuTab extends StatefulWidget {
  const TapuTab({super.key});
  @override
  State<TapuTab> createState() => _TapuTabState();
}

class _TapuTabState extends State<TapuTab> {
  final _bedel = TextEditingController();
  final _alici = TextEditingController(text: Ulke.ispanya ? '' : '2');
  final _satici = TextEditingController(text: Ulke.ispanya ? '0' : '2');
  final _aliciEk = TextEditingController(text: '0');
  final _saticiEk = TextEditingController(text: '0');
  TapuSonuc? _r;

  @override
  void dispose() {
    for (final c in [_bedel, _alici, _satici, _aliciEk, _saticiEk]) {
      c.dispose();
    }
    super.dispose();
  }

  void _hesapla() {
    final b = tutarOku(_bedel.text);
    if (Ulke.ispanya && b != null && parseNum(_alici.text) == null) {
      snack(context, L.t('ulke.itp_girin'));
      return;
    }
    if (b == null) {
      snack(context, L.t('calculators_ek.tapuda_beyan_edilen_bedeli_girin'));
      return;
    }
    setState(() => _r = CalcEk.tapu(b,
        aliciOran: parseNum(_alici.text) ?? 0,
        saticiOran: parseNum(_satici.text) ?? 0,
        aliciDigerMasraf: tutarOku(_aliciEk.text) ?? 0,
        saticiDigerMasraf: tutarOku(_saticiEk.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_bedel, L.t('calculators_ek.tapuda_beyan_edilen_bedel'), suffix: Para.simge, para: true),
      Row(children: [
        Expanded(child: textField(_alici, L.t('calculators_ek.alici_harc_orani'), suffix: '%', number: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_satici, L.t('calculators_ek.satici_harc_orani'), suffix: '%', number: true)),
      ]),
      Row(children: [
        Expanded(child: textField(_aliciEk, L.t('calculators_ek.alici_ek_masraf'), suffix: Para.simge, para: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_saticiEk, L.t('calculators_ek.satici_ek_masraf'), suffix: Para.simge, para: true)),
      ]),
      FilledButton(onPressed: _hesapla, child: Text(L.t('calculators_ek.hesapla'))),
      if (r != null)
        _Sonuc([
          MapEntry(L.t('calculators_ek.alici_harci'), tl(r.aliciHarc)),
          MapEntry(L.t('calculators_ek.satici_harci'), tl(r.saticiHarc)),
          MapEntry(L.t('calculators_ek.alicinin_toplam_masrafi'), tl(r.aliciToplam)),
          MapEntry(L.t('calculators_ek.saticinin_toplam_masrafi'), tl(r.saticiToplam)),
        ]),
      _not(L.t('calculators_ek.harc_oranlari_varsayilan_2_alici')),
    ]);
  }
}

/// Alan birimi çevirici ve net/brüt m².
class AlanTab extends StatefulWidget {
  const AlanTab({super.key});
  @override
  State<AlanTab> createState() => _AlanTabState();
}

class _AlanTabState extends State<AlanTab> {
  final _deger = TextEditingController();
  final _brut = TextEditingController();
  final _kayip = TextEditingController(text: '15');
  AlanBirimi _kaynak = AlanBirimi.donum;

  @override
  void dispose() {
    _deger.dispose();
    _brut.dispose();
    _kayip.dispose();
    super.dispose();
  }

  String _sayi(double v) {
    final s = v.toStringAsFixed(4);
    return s.replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    final d = parseNum(_deger.text);
    final brut = tutarOku(_brut.text);
    final kayip = parseNum(_kayip.text) ?? 0;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(
          flex: 3,
          child: textField(_deger, L.t('calculators_ek.alan'), number: true),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<AlanBirimi>(
              value: _kaynak,
              isExpanded: true,
              decoration: InputDecoration(labelText: L.t('calculators_ek.birim'), border: OutlineInputBorder()),
              items: [for (final b in AlanBirimi.values) DropdownMenuItem(value: b, child: Text(b.ad))],
              onChanged: (v) => setState(() => _kaynak = v ?? _kaynak),
            ),
          ),
        ),
      ]),
      FilledButton(onPressed: () => setState(() {}), child: Text(L.t('calculators_ek.cevir'))),
      if (d != null)
        _Sonuc([
          for (final b in AlanBirimi.values)
            if (b != _kaynak) MapEntry(b.ad, _sayi(CalcEk.alanCevir(d, _kaynak, b))),
        ]),
      const SizedBox(height: 20),
      Text(L.t('calculators_ek.brut_net_metrekare'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: textField(_brut, L.t('calculators_ek.brut_m2'), suffix: L.t('calculators_ek.m2'), para: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_kayip, L.t('calculators_ek.kayip_orani'), suffix: '%', number: true)),
      ]),
      FilledButton(onPressed: () => setState(() {}), child: Text(L.t('calculators_ek.net_m2_hesapla'))),
      if (brut != null)
        _Sonuc([
          MapEntry(L.t('calculators_ek.net_m2'), _sayi(CalcEk.netM2(brut, kayip))),
          MapEntry(L.t('calculators_ek.net_m2_girdiyi_net_sayarsak'), _sayi(CalcEk.brutM2(brut, kayip))),
        ]),
      _not(L.t('calculators_ek.1_donum_1000_m2_alinir')),
    ]);
  }
}

/// m² fiyatı ve pazarlık.
class BirimFiyatTab extends StatefulWidget {
  const BirimFiyatTab({super.key});
  @override
  State<BirimFiyatTab> createState() => _BirimFiyatTabState();
}

class _BirimFiyatTabState extends State<BirimFiyatTab> {
  final _fiyat = TextEditingController();
  final _m2 = TextEditingController();
  final _pazarlik = TextEditingController(text: '5');
  BirimFiyatSonuc? _r;

  @override
  void dispose() {
    _fiyat.dispose();
    _m2.dispose();
    _pazarlik.dispose();
    super.dispose();
  }

  void _hesapla() {
    final f = tutarOku(_fiyat.text);
    final m = tutarOku(_m2.text);
    if (f == null || m == null || m <= 0) {
      snack(context, L.t('calculators_ek.fiyat_ve_metrekare_girin'));
      return;
    }
    setState(() => _r = CalcEk.birimFiyat(f, m, pazarlikYuzde: parseNum(_pazarlik.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_fiyat, L.t('calculators_ek.istenen_fiyat'), suffix: Para.simge, para: true),
      textField(_m2, L.t('calculators_ek.metrekare'), suffix: L.t('calculators_ek.m2'), para: true),
      textField(_pazarlik, L.t('calculators_ek.pazarlik_payi'), suffix: '%', number: true),
      FilledButton(onPressed: _hesapla, child: Text(L.t('calculators_ek.hesapla'))),
      if (r != null)
        _Sonuc([
          MapEntry(L.t('calculators_ek.m2_fiyati'), tl(r.m2Fiyat)),
          MapEntry(L.t('calculators_ek.pazarlik_sonrasi_fiyat'), tl(r.pazarlikliFiyat)),
          MapEntry(L.t('calculators_ek.pazarlik_sonrasi_m2_fiyati'), tl(r.pazarlikliM2)),
        ]),
      _not(L.t('calculators_ek.aliciya_bu_fiyat_m2_basina')),
    ]);
  }
}

/// Kira artışı.
class KiraArtisTab extends StatefulWidget {
  const KiraArtisTab({super.key});
  @override
  State<KiraArtisTab> createState() => _KiraArtisTabState();
}

class _KiraArtisTabState extends State<KiraArtisTab> {
  final _kira = TextEditingController();
  final _oran = TextEditingController();
  KiraArtisSonuc? _r;

  @override
  void initState() {
    super.initState();
    // Oran, yasal üst sınır olan TÜFE 12 aylık ortalamasıyla dolu gelir (değiştirilebilir).
    Tufe.yukle().then((t) {
      if (!mounted || t == null || _oran.text.isNotEmpty) return;
      setState(() => _oran.text = L.sayi(t.oran, 2));
    });
  }

  @override
  void dispose() {
    _kira.dispose();
    _oran.dispose();
    super.dispose();
  }

  void _hesapla() {
    final k = tutarOku(_kira.text);
    final o = parseNum(_oran.text);
    if (k == null || o == null) {
      snack(context, L.t('calculators_ek.mevcut_kira_ve_artis_oranini'));
      return;
    }
    setState(() => _r = CalcEk.kiraArtis(k, o));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_kira, L.t('calculators_ek.mevcut_aylik_kira'), suffix: Para.simge, para: true),
      textField(_oran, L.t('calculators_ek.artis_orani'), suffix: '%', number: true),
      FilledButton(onPressed: _hesapla, child: Text(L.t('calculators_ek.hesapla'))),
      if (r != null)
        _Sonuc([
          MapEntry(L.t('calculators_ek.yeni_kira'), tl(r.yeniKira)),
          MapEntry(L.t('calculators_ek.aylik_artis'), tl(r.fark)),
          MapEntry(L.t('calculators_ek.yillik_fark'), tl(r.yillikFark)),
        ]),
      if (Tufe.son != null) _not(L.t('piyasa.kira_not_hesap', {'n': L.sayi(Tufe.son!.oran, 2)})),
      _not(L.t('calculators_ek.artis_oranini_siz_girersiniz_konut')),
    ]);
  }
}
