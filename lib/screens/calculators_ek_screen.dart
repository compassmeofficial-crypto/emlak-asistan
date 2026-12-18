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

/// Konut kredisi taksit hesabı.
class KrediTab extends StatefulWidget {
  const KrediTab({super.key});
  @override
  State<KrediTab> createState() => _KrediTabState();
}

class _KrediTabState extends State<KrediTab> {
  final _tutar = TextEditingController();
  final _faiz = TextEditingController();
  final _vade = TextEditingController(text: '120');
  KrediSonuc? _r;

  @override
  void dispose() {
    _tutar.dispose();
    _faiz.dispose();
    _vade.dispose();
    super.dispose();
  }

  void _hesapla() {
    final t = parseNum(_tutar.text);
    final f = parseNum(_faiz.text);
    final v = parseNum(_vade.text);
    if (t == null || f == null || v == null || v < 1) {
      snack(context, 'Kredi tutarı, aylık faiz ve vadeyi girin.');
      return;
    }
    setState(() => _r = CalcEk.kredi(t, f, v.round()));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return ListView(padding: const EdgeInsets.all(16), children: [
      FutureBuilder<FaizVeri?>(
        future: faizYukle(),
        builder: (context, snap) {
          final son = snap.data?.son;
          if (son == null) return const SizedBox.shrink();
          final aylik = son.aylikYaklasik;
          return Card(
            color: const Color(0xFFEAF1FB),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    'TCMB referansı (${fmtDate(son.tarih)} haftası): yeni açılan konut '
                    'kredilerinin ortalama faizi yıllık %${son.yillikYuzde.toStringAsFixed(2).replaceAll('.', ',')}',
                    style: const TextStyle(fontSize: 13.5, height: 1.4)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: Text(
                        'Yaklaşık aylık %${aylik.toStringAsFixed(2).replaceAll('.', ',')} (yıllık bileşik orandan). '
                        'Bankanın teklifi farklıdır; kendi oranını girmek daha doğrudur.',
                        style: const TextStyle(fontSize: 12, color: Colors.black54, height: 1.35)),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _faiz.text = aylik.toStringAsFixed(2).replaceAll('.', ',')),
                    child: const Text('Kullan'),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
      textField(_tutar, 'Kredi tutarı', suffix: '₺', number: true),
      textField(_faiz, 'Aylık faiz oranı', suffix: '%', number: true),
      textField(_vade, 'Vade', suffix: 'ay', number: true),
      FilledButton(onPressed: _hesapla, child: const Text('Hesapla')),
      if (r != null)
        _Sonuc([
          MapEntry('Aylık taksit', tl(r.taksit)),
          MapEntry('Toplam geri ödeme', tl(r.toplamOdeme)),
          MapEntry('Toplam faiz', tl(r.toplamFaiz)),
        ]),
      _not('Eşit taksitli (anüite) hesaptır. Dosya masrafı, sigorta ve ekspertiz ücreti dahil değildir. '
          'Faiz oranını bankadan öğrenin; bu bir teklif değildir. Referans oran TCMB (EVDS) haftalık istatistiğidir.'),
    ]);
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
