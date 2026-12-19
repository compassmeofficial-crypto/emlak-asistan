import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../emsal_bank.dart';
import '../models.dart';
import '../services/pdf_service.dart';
import '../birimfiyat.dart';
import '../kfe_yukle.dart';
import '../valuation.dart';
import '../widgets.dart';
import 'paywall.dart';

class ValuationScreen extends StatefulWidget {
  const ValuationScreen({super.key, this.mulk});

  /// Portföydeki bir mülk için açılırsa alanlar doldurulur ve sonuç mülke kaydedilir.
  final Mulk? mulk;

  @override
  State<ValuationScreen> createState() => _ValuationScreenState();
}

class _ValuationScreenState extends State<ValuationScreen> {
  final _m2 = TextEditingController();
  final _yas = TextEditingController();
  final _kat = TextEditingController();
  final _toplamKat = TextEditingController();
  String _asansor = '?';
  String _otopark = '?';
  final List<EmsalVeri> _comps = [];

  /// Kapanış bankasından gelen emsaller (aynı kaydı iki kez eklememek için).
  final Map<EmsalVeri, BankComp> _kaynak = {};
  ValuationResult? _result;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final m = widget.mulk;
    if (m != null) {
      _m2.text = m.m2 == 0 ? '' : m.m2.toStringAsFixed(0);
      _yas.text = '${m.binaYasi}';
      _kat.text = '${m.kat}';
      _toplamKat.text = m.toplamKat == null ? '' : '${m.toplamKat}';
      _asansor = m.asansor ? '1' : '0';
      _otopark = m.otopark ? '1' : '0';
      // Kayıtlı mülk için uygun emsaller bankadan kendiliğinden gelir.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _emsalleriOtomatikGetir();
      });
    }
  }

  void _emsalleriOtomatikGetir() {
    final m = widget.mulk;
    if (m == null) return;
    final found = context.read<AppState>().bankaEmsalleri(m);
    if (found.isEmpty) return;
    setState(() {
      for (final b in found) {
        _comps.add(b.comp);
        _kaynak[b.comp] = b;
      }
    });
  }

  @override
  void dispose() {
    _m2.dispose();
    _yas.dispose();
    _kat.dispose();
    _toplamKat.dispose();
    super.dispose();
  }

  SubjectProperty _subject() => SubjectProperty(
        areaM2: parseNum(_m2.text) ?? 0,
        buildingAge: int.tryParse(_yas.text.trim()),
        floor: int.tryParse(_kat.text.trim()),
        totalFloors: int.tryParse(_toplamKat.text.trim()),
        hasElevator: triToBool(_asansor),
        hasParking: triToBool(_otopark),
      );

  Future<void> _addComp() async {
    final m2 = TextEditingController();
    final fiyat = TextEditingController();
    final km = TextEditingController(text: '0');
    final gun = TextEditingController(text: '0');
    final yas = TextEditingController();
    final kat = TextEditingController();
    final toplam = TextEditingController();
    var asansor = '?';
    var otopark = '?';
    String? err;

    final comp = await showDialog<EmsalVeri>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Emsal ekle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 4),
                textField(m2, 'Alan', suffix: 'm²', number: true),
                textField(fiyat, 'Fiyat', suffix: '₺', number: true),
                textField(km, 'Uzaklık', suffix: 'km', number: true),
                textField(gun, 'Kaç gün önce satıldı/ilan verildi',
                    keyboard: TextInputType.number),
                Row(children: [
                  Expanded(child: textField(yas, 'Bina yaşı', keyboard: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(
                      child: textField(kat, 'Kat',
                          keyboard: const TextInputType.numberWithOptions(signed: true))),
                  const SizedBox(width: 8),
                  Expanded(child: textField(toplam, 'Toplam', keyboard: TextInputType.number)),
                ]),
                ChipSelect(
                    label: 'Asansör',
                    options: triOptions,
                    value: asansor,
                    onChanged: (v) => setLocal(() => asansor = v)),
                ChipSelect(
                    label: 'Otopark',
                    options: triOptions,
                    value: otopark,
                    onChanged: (v) => setLocal(() => otopark = v)),
                if (err != null)
                  Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                final a = parseNum(m2.text);
                final p = parseNum(fiyat.text);
                if (a == null || a <= 0 || p == null || p <= 0) {
                  setLocal(() => err = 'Alan ve fiyat girilmeli.');
                  return;
                }
                Navigator.pop(
                  ctx,
                  EmsalVeri(
                    areaM2: a,
                    price: p,
                    distanceKm: parseNum(km.text) ?? 0,
                    ageDays: int.tryParse(gun.text.trim()) ?? 0,
                    buildingAge: int.tryParse(yas.text.trim()),
                    floor: int.tryParse(kat.text.trim()),
                    totalFloors: int.tryParse(toplam.text.trim()),
                    hasElevator: triToBool(asansor),
                    hasParking: triToBool(otopark),
                  ),
                );
              },
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
    if (comp != null && mounted) {
      setState(() {
        _comps.add(comp);
        _result = null;
      });
    }
  }

  void _bankadanGetir() {
    final m = widget.mulk;
    if (m == null) return;
    final found = context.read<AppState>().bankaEmsalleri(m);
    final bulunan = found
        .where((b) => !_kaynak.values.any((k) => k.mulk.id == b.mulk.id))
        .toList();
    if (bulunan.isEmpty) {
      snack(
          context,
          found.isEmpty
              ? 'Uygun kapanmış iş yok. "Satıldı" veya "Kiralandı" durumundaki '
                  'mülklere kapanış fiyatı girdikçe banka dolar.'
              : 'Bankadaki emsallerin hepsi zaten listede.');
      return;
    }
    setState(() {
      for (final b in bulunan) {
        _comps.add(b.comp);
        _kaynak[b.comp] = b;
      }
      _result = null;
    });
    snack(context, '${bulunan.length} emsal bankadan eklendi.');
  }

  Future<void> _csvYapistir() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Emsalleri yapıştır'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Excel veya CSV\'den başlık satırıyla birlikte yapıştırın. '
                'Sütunlar: alan, fiyat (zorunlu); uzaklık, gün, bina yaşı, kat, '
                'toplam kat, asansör, otopark.',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: c,
                minLines: 6,
                maxLines: 10,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'alan;fiyat;uzaklık;gün\n100;5.000.000;0,5;30',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('İçe aktar')),
        ],
      ),
    );
    if (text == null || !mounted) return;
    final r = EmsalCsv.parse(text);
    setState(() {
      _comps.addAll(r.comps);
      if (r.comps.isNotEmpty) _result = null;
    });
    final msg = StringBuffer('${r.comps.length} emsal eklendi.');
    if (r.errors.isNotEmpty) msg.write(' ${r.errors.first}');
    snack(context, msg.toString());
  }

  Future<void> _hesapla() async {
    final s = context.read<AppState>();
    setState(() => _busy = true);
    final limit = await s.degerlemeHakkiMesaji();
    if (!mounted) return;
    if (limit != null) {
      setState(() => _busy = false);
      await showPaywall(context, reason: limit);
      return;
    }
    final r = ValuationEngine.compute(_subject(), _comps);
    if (r.ok) {
      await s.kaydetDegerleme(
        DegerlemeKaydi(
          mulkId: widget.mulk?.id,
          alt: r.low,
          orta: r.mid,
          ust: r.high,
          guven: r.confidence,
          aciklama: r.explanation.join('\n'),
        ),
        emsaller: widget.mulk?.id == null ? null : _comps,
      );
    }
    if (!mounted) return;
    setState(() {
      _result = r;
      _busy = false;
    });
  }

  Future<void> _pdf() async {
    final r = _result;
    if (r == null || !r.ok) return;
    final s = context.read<AppState>();
    final sub = _subject();
    final base = widget.mulk;
    final temp = Mulk(
      id: base?.id,
      ada: base?.ada ?? '',
      parsel: base?.parsel ?? '',
      baslik: base?.baslik ?? 'Hızlı değerleme',
      tur: base?.tur ?? 'daire',
      islem: base?.islem ?? 'satilik',
      il: base?.il ?? '',
      ilce: base?.ilce ?? '',
      mahalle: base?.mahalle ?? '',
      m2: sub.areaM2,
      oda: base?.oda ?? 0,
      kat: sub.floor ?? 0,
      toplamKat: sub.totalFloors,
      binaYasi: sub.buildingAge ?? 0,
      asansor: sub.hasElevator ?? false,
      otopark: sub.hasParking ?? false,
      fiyat: base?.fiyat ?? 0,
    );
    try {
      final resmi = <String>[];
      try {
        final bf = await birimFiyatYukle();
        final d = devletTahmini(bf,
            il: temp.il, tur: temp.tur, islem: temp.islem, m2: temp.m2);
        if (d.tamam) {
          resmi.add('${d.kaynak}: ${d.ilAdi}${d.turkiyeOrtalamasi ? ' (il verisi yok, Türkiye ortalaması)' : ''}, '
              '${d.donem}: ${PdfService.tl(d.birim!)}/m²');
          if (d.toplam != null) {
            resmi.add('Bu alan için yaklaşık ${PdfService.tl(d.toplamDusuk!)} - ${PdfService.tl(d.toplamYuksek!)} '
                '(il ortalaması ±%${(belirsizlik * 100).round()}, varsayımdır)');
          }
        } else if (d.neden != null) {
          resmi.add(d.neden!);
        }
      } catch (_) {}
      final bytes = await PdfService.propertyPdfBytes(
        mulk: temp,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        degerleme: r,
        resmiVeri: resmi,
        imza: !s.isPro,
      );
      await PdfService.shareBytes(bytes, 'Değerleme - ${temp.baslik}', text: temp.baslik);
    } catch (e) {
      if (mounted) snack(context, 'PDF oluşturulamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mulk == null ? 'Hızlı değerleme' : 'Değerle: ${widget.mulk!.baslik}',
            overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('1. Değerlenecek mülk'),
          const SizedBox(height: 12),
          textField(_m2, 'Alan', suffix: 'm²', number: true),
          Row(children: [
            Expanded(child: textField(_yas, 'Bina yaşı', keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(
                child: textField(_kat, 'Kat',
                    keyboard: const TextInputType.numberWithOptions(signed: true))),
            const SizedBox(width: 8),
            Expanded(
                child: textField(_toplamKat, 'Toplam kat', keyboard: TextInputType.number)),
          ]),
          ChipSelect(
              label: 'Asansör',
              options: triOptions,
              value: _asansor,
              onChanged: (v) => setState(() => _asansor = v)),
          ChipSelect(
              label: 'Otopark',
              options: triOptions,
              value: _otopark,
              onChanged: (v) => setState(() => _otopark = v)),
          SectionTitle(
            '2. Emsaller (${_comps.length}, en az ${ValuationEngine.minComps})',
            trailing: TextButton.icon(
              onPressed: _addComp,
              icon: const Icon(Icons.add),
              label: const Text('Emsal ekle'),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              if (widget.mulk != null)
                OutlinedButton.icon(
                  onPressed: _bankadanGetir,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Bankadan getir'),
                ),
              OutlinedButton.icon(
                onPressed: _csvYapistir,
                icon: const Icon(Icons.content_paste),
                label: const Text('Excel/CSV yapıştır'),
              ),
            ],
          ),
          if (_comps.isEmpty)
            const Text('Aynı bölgedeki benzer satış veya ilanları ekleyin. '
                'Ne kadar yakın, yeni ve çok emsal girerseniz güven puanı o kadar yükselir.'),
          for (var i = 0; i < _comps.length; i++)
            Card(
              child: ListTile(
                title: Text('${_comps[i].areaM2.toStringAsFixed(0)} m² · ${tl(_comps[i].price)}'),
                subtitle: Text('${tl(_comps[i].unitPrice)}/m² · '
                    '${_comps[i].distanceKm.toStringAsFixed(1)} km · ${_comps[i].ageDays} gün önce'
                    '${_kaynak[_comps[i]] == null ? '' : '\n${_kaynak[_comps[i]]!.etiket}'}'),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _kaynak.remove(_comps[i]);
                    _comps.removeAt(i);
                    _result = null;
                  }),
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _hesapla,
            icon: const Icon(Icons.analytics_outlined),
            label: const Text('Değeri hesapla'),
          ),
          if (r != null) ...[
            const SizedBox(height: 16),
            if (!r.ok)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(r.explanation.join('\n'),
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600)),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Değer aralığı',
                          style: Theme.of(context).textTheme.labelLarge),
                      Text('${tlRound(r.low)} - ${tlRound(r.high)}',
                          style: Theme.of(context).textTheme.headlineSmall),
                      Text('Orta değer: ${tlRound(r.mid)}'),
                      const SizedBox(height: 12),
                      Text('Güven puanı: ${r.confidence}/100'),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: r.confidence / 100),
                      const SizedBox(height: 12),
                      for (final line in r.explanation)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• $line'),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        'Bilgilendirme amaçlı istatistiksel tahmindir; resmi değerleme raporu değildir.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _pdf,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('PDF olarak paylaş'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
