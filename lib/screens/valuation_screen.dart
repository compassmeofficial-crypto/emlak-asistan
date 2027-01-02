import 'dil_menusu.dart';
import '../l10n.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../bolge_degeri.dart';
import '../models.dart';
import '../services/pdf_service.dart';
import '../birimfiyat.dart';
import '../kfe_yukle.dart';
import '../valuation.dart';
import '../widgets.dart';
import '../tutar.dart';
import 'paywall.dart';

/// Mülkün değerini kullanıcının aynı bölgedeki kendi mülklerinden hesaplar (en az [BolgeDegeri.enAz] mülk).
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
  bool _asansor = false, _otopark = false;
  String _manzara = '';
  MulkBolgesi? _bolge;
  ValuationResult? _result;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final m = widget.mulk;
    if (m != null) {
      _bolge = MulkBolgesi(m);
      _m2.text = m.m2 == 0 ? '' : tutarYaz(m.m2);
      _yas.text = '${m.binaYasi}';
      _kat.text = '${m.kat}';
      _toplamKat.text = m.toplamKat == null ? '' : '${m.toplamKat}';
      _asansor = m.asansor;
      _otopark = m.otopark;
      _manzara = m.manzara;
    }
  }

  @override
  void dispose() {
    _m2.dispose();
    _yas.dispose();
    _kat.dispose();
    _toplamKat.dispose();
    super.dispose();
  }

  /// Ekrandaki bilgilerle değerlenen mülk; kayıtlı mülk değiştirilmez.
  Mulk _hedef() {
    final m = widget.mulk, b = _bolge;
    int? sayi(TextEditingController c) => int.tryParse(latinRakam(c.text.trim()));
    return Mulk(
      id: m?.id,
      ada: m?.ada ?? '',
      parsel: m?.parsel ?? '',
      baslik: m?.baslik ?? L.t('valuation.hizli_degerleme'),
      tur: b?.tur ?? 'daire',
      islem: b?.islem ?? 'satilik',
      il: b?.il ?? '',
      ilce: b?.ilce ?? '',
      mahalle: b?.mahalle ?? '',
      m2: tutarOku(_m2.text) ?? 0,
      oda: m?.oda ?? 0,
      kat: sayi(_kat) ?? 0,
      toplamKat: sayi(_toplamKat),
      binaYasi: sayi(_yas) ?? 0,
      asansor: _asansor,
      otopark: _otopark,
      fiyat: m?.fiyat ?? 0,
    )..manzara = _manzara;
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
    final hedef = _hedef();
    double Function(int)? bugune;
    try {
      bugune = bugunePayi(await birimFiyatYukle(), il: hedef.il, tur: hedef.tur, islem: hedef.islem);
    } catch (_) {}
    if (!mounted) return;
    final r = BolgeDegeri.hesapla(hedef, s.mulkler, bugune: bugune);
    if (r.ok) {
      await s.kaydetDegerleme(DegerlemeKaydi(
        mulkId: widget.mulk?.id,
        alt: r.low,
        orta: r.mid,
        ust: r.high,
        guven: r.confidence,
        aciklama: r.explanation.join('\n'),
      ));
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
    final temp = _hedef();
    if (await pdfDiliSor(context) == null || !mounted) return;
    try {
      await L.pdfIcinCalistir(() async {
      final resmi = <String>[];
      try {
        final bf = await birimFiyatYukle();
        final d = devletTahmini(bf,
            il: temp.il, tur: temp.tur, islem: temp.islem);
        if (d.tamam) {
          resmi.add(L.p('valuation.pdf_resmi_kaynak', {'kaynak': d.kaynak, 'il': d.ilAdi, 'not': d.turkiyeOrtalamasi ? L.p('valuation.pdf_il_verisi_yok') : '', 'donem': d.donem, 'birim': PdfService.tl(d.birim!)}));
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

  Widget _uyari(String metin) => Card(
        color: Theme.of(context).colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(metin,
              style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer, fontWeight: FontWeight.w600)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final mulkler = context.watch<AppState>().mulkler;
    final b = _bolge;
    final bolgeler = widget.mulk == null ? BolgeDegeri.bolgeler(mulkler) : const <(MulkBolgesi, int)>[];
    final baz = b == null ? const <Mulk>[] : BolgeDegeri.uygunlar(mulkler, b, haric: widget.mulk?.id);
    final yeter = baz.length >= BolgeDegeri.enAz;
    final yapili = b == null || anaTur(b.tur) != 'arsa';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mulk == null ? L.t('valuation.hizli_degerleme') : L.t('valuation.degerle_baslik', {'baslik': widget.mulk!.baslik}),
            overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (bolgeler.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: b?.anahtar,
                isExpanded: true,
                decoration: InputDecoration(labelText: L.t('valuation.bolge'), border: const OutlineInputBorder()),
                items: [
                  for (final (x, n) in bolgeler)
                    DropdownMenuItem(
                        value: x.anahtar,
                        child: Text('${x.ad} ($n) · ${mulkTurleri[x.tur] ?? x.tur} · ${L.t(x.islem == 'kiralik' ? 'valuation.kiralik' : 'valuation.satilik')}',
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() {
                  _bolge = bolgeler.firstWhere((x) => x.$1.anahtar == v).$1;
                  _result = null;
                }),
              ),
            ),
          if (widget.mulk == null && !bolgeler.any((x) => x.$2 >= BolgeDegeri.enAz))
            _uyari(L.t('valuation.hic_yok', {'min': BolgeDegeri.enAz}))
          else if (b != null && !b.tamam)
            _uyari(L.t('valuation.mahalle_yok'))
          else if (b != null && !yeter)
            _uyari(L.t('valuation.bes_gerekli', {'bolge': b.ad, 'min': BolgeDegeri.enAz, 'n': baz.length})),
          const SizedBox(height: 12),
          Text(L.t('valuation.1_degerlenecek_mulk')),
          const SizedBox(height: 12),
          // İkişerli dizilir: üçü yan yana dururken etiketler kesiliyordu.
          Row(children: [
            Expanded(child: textField(_m2, L.t('valuation.alan'), suffix: L.t('valuation.m2'), para: true)),
            const SizedBox(width: 8),
            Expanded(
                child: yapili
                    ? textField(_yas, L.t('valuation.bina_yasi'), keyboard: TextInputType.number)
                    : const SizedBox.shrink()),
          ]),
          if (yapili) ...[
            Row(children: [
              Expanded(
                  child: textField(_kat, L.t('valuation.kat'),
                      keyboard: const TextInputType.numberWithOptions(signed: true))),
              const SizedBox(width: 8),
              Expanded(
                  child: textField(_toplamKat, L.t('valuation.toplam_kat'), keyboard: TextInputType.number)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.asansor_var')),
              value: _asansor,
              onChanged: (v) => setState(() => _asansor = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('portfolio.otopark_var')),
              value: _otopark,
              onChanged: (v) => setState(() => _otopark = v),
            ),
          ],
          ChipSelect(
              label: L.t('manzara.baslik'),
              options: manzaraSecenekleri,
              value: _manzara,
              onChanged: (v) => setState(() => _manzara = v)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy || !yeter ? null : _hesapla,
            icon: const Icon(Icons.analytics_outlined),
            label: Text(L.t('valuation.degeri_hesapla')),
          ),
          if (r != null) ...[
            const SizedBox(height: 16),
            if (!r.ok)
              _uyari(r.explanation.join('\n'))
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
          if (baz.isNotEmpty) ...[
            SectionTitle(L.t('valuation.baz_mulkler', {'n': baz.length})),
            for (final m in baz)
              Card(
                child: ListTile(
                  title: Text(m.baslik),
                  subtitle: Text('${m.m2.toStringAsFixed(0)} m² · '
                      '${tl(BolgeDegeri.gercek(m) ? m.kapanisFiyat! : m.fiyat)} · '
                      '${L.t(BolgeDegeri.gercek(m) ? 'valuation.gerceklesen' : 'emsal_bank.ilan_fiyati')}'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
