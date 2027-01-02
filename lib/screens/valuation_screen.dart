import 'dil_menusu.dart';
import '../l10n.dart';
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
import '../tutar.dart';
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
      _m2.text = m.m2 == 0 ? '' : tutarYaz(m.m2);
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
        areaM2: tutarOku(_m2.text) ?? 0,
        buildingAge: int.tryParse(latinRakam(_yas.text.trim())),
        floor: int.tryParse(latinRakam(_kat.text.trim())),
        totalFloors: int.tryParse(latinRakam(_toplamKat.text.trim())),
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
          title: Text(L.t('valuation.emsal_ekle')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 4),
                textField(m2, L.t('valuation.alan'), suffix: L.t('valuation.m2'), para: true),
                textField(fiyat, L.t('valuation.fiyat'), suffix: '₺', para: true),
                textField(km, L.t('valuation.uzaklik'), suffix: 'km', number: true),
                textField(gun, L.t('valuation.kac_gun_once_satildi_ilan'),
                    keyboard: TextInputType.number),
                Row(children: [
                  Expanded(child: textField(yas, L.t('valuation.bina_yasi'), keyboard: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(
                      child: textField(kat, L.t('valuation.kat'),
                          keyboard: const TextInputType.numberWithOptions(signed: true))),
                  const SizedBox(width: 8),
                  Expanded(child: textField(toplam, L.t('valuation.toplam'), keyboard: TextInputType.number)),
                ]),
                ChipSelect(
                    label: L.t('valuation.asansor'),
                    options: triOptions,
                    value: asansor,
                    onChanged: (v) => setLocal(() => asansor = v)),
                ChipSelect(
                    label: L.t('valuation.otopark'),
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
                child: Text(L.t('valuation.vazgec'))),
            FilledButton(
              onPressed: () {
                final a = tutarOku(m2.text);
                final p = tutarOku(fiyat.text);
                if (a == null || a <= 0 || p == null || p <= 0) {
                  setLocal(() => err = L.t('valuation.alan_ve_fiyat_girilmeli'));
                  return;
                }
                Navigator.pop(
                  ctx,
                  EmsalVeri(
                    areaM2: a,
                    price: p,
                    distanceKm: parseNum(km.text) ?? 0,
                    ageDays: int.tryParse(latinRakam(gun.text.trim())) ?? 0,
                    buildingAge: int.tryParse(latinRakam(yas.text.trim())),
                    floor: int.tryParse(latinRakam(kat.text.trim())),
                    totalFloors: int.tryParse(latinRakam(toplam.text.trim())),
                    hasElevator: triToBool(asansor),
                    hasParking: triToBool(otopark),
                  ),
                );
              },
              child: Text(L.t('valuation.ekle')),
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
              ? L.t('valuation.uygun_kapanmis_is_yok_satildi')
              : L.t('valuation.bankadaki_emsallerin_hepsi_zaten_l'));
      return;
    }
    setState(() {
      for (final b in bulunan) {
        _comps.add(b.comp);
        _kaynak[b.comp] = b;
      }
      _result = null;
    });
    snack(context, L.t('valuation.n_emsal_banka', {'n': bulunan.length}));
  }

  Future<void> _csvYapistir() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('valuation.emsalleri_yapistir')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                L.t('valuation.excel_veya_csv_den_baslik'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: c,
                minLines: 6,
                maxLines: 10,
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: L.t('valuation.alan_fiyat_uzaklik_gun_100'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(L.t('valuation.vazgec'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: Text(L.t('valuation.ice_aktar'))),
        ],
      ),
    );
    if (text == null || !mounted) return;
    final r = EmsalCsv.parse(text);
    setState(() {
      _comps.addAll(r.comps);
      if (r.comps.isNotEmpty) _result = null;
    });
    final msg = StringBuffer(L.t('valuation.n_emsal_eklendi', {'n': r.comps.length}));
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
    // Hızlı değerlemede mülkün ili ve türü bilinmez; orada emsal fiyatı olduğu gibi kalır.
    double Function(int)? bugune;
    final mulk = widget.mulk;
    if (mulk != null) {
      try {
        bugune = bugunePayi(await birimFiyatYukle(), il: mulk.il, tur: mulk.tur, islem: mulk.islem);
      } catch (_) {}
      if (!mounted) return;
    }
    final r = ValuationEngine.compute(_subject(), _comps, bugune: bugune);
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
      baslik: base?.baslik ?? L.t('valuation.hizli_degerleme'),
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
    if (await pdfDiliSor(context) == null || !mounted) return;
    try {
      await L.pdfIcinCalistir(() async {
      final resmi = <String>[];
      try {
        final bf = await birimFiyatYukle();
        final d = devletTahmini(bf,
            il: temp.il, tur: temp.tur, islem: temp.islem, m2: temp.m2);
        if (d.tamam) {
          resmi.add(L.p('valuation.pdf_resmi_kaynak', {'kaynak': d.kaynak, 'il': d.ilAdi, 'not': d.turkiyeOrtalamasi ? L.p('valuation.pdf_il_verisi_yok') : '', 'donem': d.donem, 'birim': PdfService.tl(d.birim!)}));
          if (d.toplam != null) {
            resmi.add(L.p('valuation.pdf_bu_alan', {'alt': PdfService.tl(d.toplamDusuk!), 'ust': PdfService.tl(d.toplamYuksek!), 'yuzde': (belirsizlik * 100).round()}));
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
        yetkiNo: s.yetkiNo,
      );
      await PdfService.shareBytes(bytes, L.p('valuation.pdf_baslik', {'baslik': temp.baslik}), text: temp.baslik);
      });
    } catch (e) {
      if (mounted) snack(context, L.t('valuation.pdf_olusturulamadi', {'hata': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mulk == null ? L.t('valuation.hizli_degerleme') : L.t('valuation.degerle_baslik', {'baslik': widget.mulk!.baslik}),
            overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(L.t('valuation.1_degerlenecek_mulk')),
          const SizedBox(height: 12),
          // İkişerli dizilir: üçü yan yana dururken etiketler kesiliyordu.
          Row(children: [
            Expanded(child: textField(_m2, L.t('valuation.alan'), suffix: L.t('valuation.m2'), para: true)),
            const SizedBox(width: 8),
            Expanded(child: textField(_yas, L.t('valuation.bina_yasi'), keyboard: TextInputType.number)),
          ]),
          Row(children: [
            Expanded(
                child: textField(_kat, L.t('valuation.kat'),
                    keyboard: const TextInputType.numberWithOptions(signed: true))),
            const SizedBox(width: 8),
            Expanded(
                child: textField(_toplamKat, L.t('valuation.toplam_kat'), keyboard: TextInputType.number)),
          ]),
          ChipSelect(
              label: L.t('valuation.asansor'),
              options: triOptions,
              value: _asansor,
              onChanged: (v) => setState(() => _asansor = v)),
          ChipSelect(
              label: L.t('valuation.otopark'),
              options: triOptions,
              value: _otopark,
              onChanged: (v) => setState(() => _otopark = v)),
          SectionTitle(
            L.t('valuation.emsaller_baslik', {'n': _comps.length, 'min': ValuationEngine.minComps}),
            trailing: TextButton.icon(
              onPressed: _addComp,
              icon: const Icon(Icons.add),
              label: Text(L.t('valuation.emsal_ekle')),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              if (widget.mulk != null)
                OutlinedButton.icon(
                  onPressed: _bankadanGetir,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(L.t('valuation.bankadan_getir')),
                ),
              OutlinedButton.icon(
                onPressed: _csvYapistir,
                icon: const Icon(Icons.content_paste),
                label: Text(L.t('valuation.excel_csv_yapistir')),
              ),
            ],
          ),
          if (_comps.isEmpty)
            Text(L.t('valuation.ayni_bolgedeki_benzer_satis_veya')),
          for (var i = 0; i < _comps.length; i++)
            Card(
              child: ListTile(
                title: Text('${_comps[i].areaM2.toStringAsFixed(0)} m² · ${tl(_comps[i].price)}'),
                subtitle: Text(L.t('valuation.emsal_alt', {'birim': tl(_comps[i].unitPrice), 'km': _comps[i].distanceKm.toStringAsFixed(1), 'gun': _comps[i].ageDays}) +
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
            label: Text(L.t('valuation.degeri_hesapla')),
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
                      Text(L.t('valuation.deger_araligi'),
                          style: Theme.of(context).textTheme.labelLarge),
                      Text('${tlRound(r.low)} - ${tlRound(r.high)}',
                          style: Theme.of(context).textTheme.headlineSmall),
                      Text(L.t('valuation.orta_deger', {'tutar': tlRound(r.mid)})),
                      const SizedBox(height: 12),
                      Text(L.t('valuation.guven_puani', {'n': r.confidence})),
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
                        L.t('valuation.bilgilendirme_amacli_istatistiksel'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _pdf,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(L.t('valuation.pdf_olarak_paylas')),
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
