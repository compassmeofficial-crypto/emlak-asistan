import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../calculators_ek.dart';
import '../faiz.dart';
import '../kfe_yukle.dart';
import '../widgets.dart';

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
      child: Text(metin, style: const TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.4)),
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

  static String _bicim(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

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
    final t = parseNum(_tutar.text);
    final a = _aylikOran();
    final v = parseNum(_vade.text);
    if (t == null || a == null || v == null || v < 1) {
      snack(context, 'Kredi tutarı, faiz oranı ve vadeyi girin.');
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
    final tutar = parseNum(_tutar.text);
    final vade = parseNum(_vade.text);
    return ListView(controller: _kaydir, padding: const EdgeInsets.all(16), children: [
      if (t != null)
        Card(
          color: const Color(0xFFEAF1FB),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Text(
                    'TCMB referansı (${fmtDate(t.tarih)} haftası): yeni açılan konut kredilerinin '
                    'ortalama faizi yıllık %${_bicim(t.yillikYuzde)} '
                    '(aylık yaklaşık %${_bicim(t.aylikYaklasik)}). '
                    'Bu yalnızca öneridir; aşağıdaki oranı istediğiniz gibi değiştirin.',
                    style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ),
              TextButton(onPressed: _tcmbKullan, child: const Text('TCMB')),
            ]),
          ),
        ),
      textField(_tutar, 'Kredi tutarı', suffix: '₺', number: true),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Yıllık oran')),
            ButtonSegment(value: false, label: Text('Aylık oran')),
          ],
          selected: {_yillik},
          onSelectionChanged: (s) => _turDegistir(s.first),
        ),
      ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton.outlined(
          tooltip: 'Oranı 0,25 puan azalt',
          onPressed: () => _adim(-0.25),
          icon: const Icon(Icons.remove),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: textField(_faiz, _yillik ? 'Yıllık faiz oranı' : 'Aylık faiz oranı', suffix: '%', number: true,
              onChanged: (_) => setState(() {
                    _kullaniciDokundu = true;
                    _r = null;
                  })),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Oranı 0,25 puan artır',
          onPressed: () => _adim(0.25),
          icon: const Icon(Icons.add),
        ),
      ]),
      if (aylik != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
              _yillik
                  ? 'Eşdeğer aylık oran: %${aylik.toStringAsFixed(3).replaceAll('.', ',')} (bileşik)'
                  : 'Eşdeğer yıllık bileşik oran: %${_bicim(CalcEk.aylikdanYillik(aylik))}',
              style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
        ),
      Wrap(spacing: 8, children: [
        for (final ay in const [60, 84, 120, 180, 240])
          ChoiceChip(
            label: Text('$ay ay'),
            selected: vade != null && vade.round() == ay,
            onSelected: (_) => setState(() {
              _vade.text = '$ay';
              _r = null;
            }),
          ),
      ]),
      const SizedBox(height: 8),
      textField(_vade, 'Vade', suffix: 'ay', number: true),
      FilledButton(onPressed: _hesapla, child: const Text('Hesapla')),
      if (r != null && _kullanilanAylik != null) ...[
        _Sonuc([
          MapEntry('Aylık taksit', tl(r.taksit)),
          MapEntry('Toplam geri ödeme', tl(r.toplamOdeme)),
          MapEntry('Toplam faiz', tl(r.toplamFaiz)),
        ]),
        if (tutar != null && vade != null)
          _Duyarlilik(tutar: tutar, vade: vade.round(), aylik: _kullanilanAylik!, yillik: _yillik),
      ],
      _not('Eşit taksitli (anüite) hesaptır. Dosya masrafı, sigorta ve ekspertiz ücreti dahil değildir. '
          'Yıllık oran bileşik kabul edilir ve aylığa (1+y)^(1/12)−1 ile çevrilir; bankanız farklı '
          'hesaplıyorsa aylık oranı doğrudan girin. Faiz oranını bankadan öğrenin; bu bir teklif değildir. '
          'Referans oran TCMB (EVDS) haftalık istatistiğidir.'),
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
    final etiket = yillik ? '1 puan' : '0,1 puan';
    final t0 = CalcEk.kredi(tutar, dusuk, vade).taksit;
    final t1 = CalcEk.kredi(tutar, yuksek, vade).taksit;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Oran değişirse', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          KeyValue('Oran $etiket düşerse taksit', tl(t0)),
          KeyValue('Oran $etiket artarsa taksit', tl(t1)),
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
  final _alici = TextEditingController(text: '2');
  final _satici = TextEditingController(text: '2');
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
    final b = parseNum(_bedel.text);
    if (b == null) {
      snack(context, 'Tapuda beyan edilen bedeli girin.');
      return;
    }
    setState(() => _r = CalcEk.tapu(b,
        aliciOran: parseNum(_alici.text) ?? 0,
        saticiOran: parseNum(_satici.text) ?? 0,
        aliciDigerMasraf: parseNum(_aliciEk.text) ?? 0,
        saticiDigerMasraf: parseNum(_saticiEk.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_bedel, 'Tapuda beyan edilen bedel', suffix: '₺', number: true),
      Row(children: [
        Expanded(child: textField(_alici, 'Alıcı harç oranı', suffix: '%', number: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_satici, 'Satıcı harç oranı', suffix: '%', number: true)),
      ]),
      Row(children: [
        Expanded(child: textField(_aliciEk, 'Alıcı ek masraf', suffix: '₺', number: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_saticiEk, 'Satıcı ek masraf', suffix: '₺', number: true)),
      ]),
      FilledButton(onPressed: _hesapla, child: const Text('Hesapla')),
      if (r != null)
        _Sonuc([
          MapEntry('Alıcı harcı', tl(r.aliciHarc)),
          MapEntry('Satıcı harcı', tl(r.saticiHarc)),
          MapEntry('Alıcının toplam masrafı', tl(r.aliciToplam)),
          MapEntry('Satıcının toplam masrafı', tl(r.saticiToplam)),
        ]),
      _not('Harç oranları varsayılan %2 (alıcı) ve %2 (satıcı) olarak gelir; güncel mevzuatı ve '
          'tapu müdürlüğünü doğrulayın. Ek masraf kutusuna döner sermaye, ekspertiz, DASK gibi '
          'kalemleri toplayıp yazabilirsiniz.'),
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
    final brut = parseNum(_brut.text);
    final kayip = parseNum(_kayip.text) ?? 0;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(
          flex: 3,
          child: textField(_deger, 'Alan', number: true),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<AlanBirimi>(
              value: _kaynak,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Birim', border: OutlineInputBorder()),
              items: [for (final b in AlanBirimi.values) DropdownMenuItem(value: b, child: Text(b.ad))],
              onChanged: (v) => setState(() => _kaynak = v ?? _kaynak),
            ),
          ),
        ),
      ]),
      FilledButton(onPressed: () => setState(() {}), child: const Text('Çevir')),
      if (d != null)
        _Sonuc([
          for (final b in AlanBirimi.values)
            if (b != _kaynak) MapEntry(b.ad, _sayi(CalcEk.alanCevir(d, _kaynak, b))),
        ]),
      const SizedBox(height: 20),
      const Text('Brüt ↔ net metrekare', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: textField(_brut, 'Brüt m²', suffix: 'm²', number: true)),
        const SizedBox(width: 12),
        Expanded(child: textField(_kayip, 'Kayıp oranı', suffix: '%', number: true)),
      ]),
      FilledButton(onPressed: () => setState(() {}), child: const Text('Net m² hesapla')),
      if (brut != null)
        _Sonuc([
          MapEntry('Net m²', _sayi(CalcEk.netM2(brut, kayip))),
          MapEntry('Net m² (girdiyi net sayarsak, brüt)', _sayi(CalcEk.brutM2(brut, kayip))),
        ]),
      _not('1 dönüm = 1000 m² alınır; bazı yörelerde yöresel dönüm farklıdır. '
          'Brüt-net kaybı yapıya göre değişir, %15 yalnızca başlangıç değeridir.'),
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
    final f = parseNum(_fiyat.text);
    final m = parseNum(_m2.text);
    if (f == null || m == null || m <= 0) {
      snack(context, 'Fiyat ve metrekare girin.');
      return;
    }
    setState(() => _r = CalcEk.birimFiyat(f, m, pazarlikYuzde: parseNum(_pazarlik.text) ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_fiyat, 'İstenen fiyat', suffix: '₺', number: true),
      textField(_m2, 'Metrekare', suffix: 'm²', number: true),
      textField(_pazarlik, 'Pazarlık payı', suffix: '%', number: true),
      FilledButton(onPressed: _hesapla, child: const Text('Hesapla')),
      if (r != null)
        _Sonuc([
          MapEntry('m² fiyatı', tl(r.m2Fiyat)),
          MapEntry('Pazarlık sonrası fiyat', tl(r.pazarlikliFiyat)),
          MapEntry('Pazarlık sonrası m² fiyatı', tl(r.pazarlikliM2)),
        ]),
      _not('Alıcıya "bu fiyat m² başına şu eder" demek ve pazarlık payını hemen göstermek için.'),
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
  void dispose() {
    _kira.dispose();
    _oran.dispose();
    super.dispose();
  }

  void _hesapla() {
    final k = parseNum(_kira.text);
    final o = parseNum(_oran.text);
    if (k == null || o == null) {
      snack(context, 'Mevcut kira ve artış oranını girin.');
      return;
    }
    setState(() => _r = CalcEk.kiraArtis(k, o));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      textField(_kira, 'Mevcut aylık kira', suffix: '₺', number: true),
      textField(_oran, 'Artış oranı', suffix: '%', number: true),
      FilledButton(onPressed: _hesapla, child: const Text('Hesapla')),
      if (r != null)
        _Sonuc([
          MapEntry('Yeni kira', tl(r.yeniKira)),
          MapEntry('Aylık artış', tl(r.fark)),
          MapEntry('Yıllık fark', tl(r.yillikFark)),
        ]),
      _not('Artış oranını siz girersiniz. Konut kiralarında yasal üst sınır, TÜİK\'in açıkladığı '
          '12 aylık TÜFE ortalamasıdır; güncel oranı TÜİK\'ten doğrulayın. Hukuki tavsiye değildir.'),
    ]);
  }
}
