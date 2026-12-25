import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' show DateFormat;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../kira.dart';
import '../form_koruma.dart';
import '../l10n.dart';
import '../models.dart';
import '../services/pdf_service.dart';
import '../theme.dart';
import '../tufe.dart';
import '../ui.dart';
import '../widgets.dart';

/// Kiradaki mülkler: aylık ödemeler, gecikenler, yıllık artış.
class KiraScreen extends StatefulWidget {
  const KiraScreen({super.key});

  @override
  State<KiraScreen> createState() => _KiraScreenState();
}

class _KiraScreenState extends State<KiraScreen> {
  bool _sadeceGeciken = false;

  @override
  void initState() {
    super.initState();
    Tufe.yukle().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final simdi = DateTime.now();
    final aktif = s.kiralar.where((k) => k.aktif(simdi)).toList();
    double beklenen = 0, tahsil = 0, geciken = 0, depozito = 0;
    for (final k in aktif) {
      final d = k.buAy(simdi);
      if (d.durum != 'yok') beklenen += k.aylik;
      if (d.durum == 'odendi') tahsil += k.aylik;
      geciken += k.gecikenTutar(simdi);
      depozito += k.depozito;
    }
    // Süresi bitmiş sözleşmeler de listede kalır (sona); yoksa açılamaz, kalan borcu görünmez.
    final liste = [
      for (final k in s.kiralar)
        if (!_sadeceGeciken || k.gecikenAylar(simdi).isNotEmpty) k,
    ]..sort((a, b) {
      final g = b.gecikenAylar(simdi).length.compareTo(a.gecikenAylar(simdi).length);
      return g != 0 ? g : (b.aktif(simdi) ? 1 : 0).compareTo(a.aktif(simdi) ? 1 : 0);
    });
    final gecikenSayi = s.kiralar.where((k) => k.gecikenAylar(simdi).isNotEmpty).length;
    return Scaffold(
      appBar: AppBar(title: Text(L.t('kira.baslik'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => kiraFormu(context),
        icon: const Icon(Icons.add),
        label: Text(L.t('kira.ekle')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _Ozet(L.t('kira.beklenen'), tl(beklenen), Renk.lacivert),
              _Ozet(L.t('kira.tahsil'), tl(tahsil), const Color(0xFF16A36A)),
              _Ozet(L.t('kira.geciken'), tl(geciken), Renk.kirmizi),
              _Ozet(L.t('kira.depozito'), tl(depozito), const Color(0xFFA9781F)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(L.t('kira.tumu')),
                selected: !_sadeceGeciken,
                onSelected: (_) => setState(() => _sadeceGeciken = false),
              ),
              ChoiceChip(
                label: Text(L.t('kira.geciken_n', {'n': gecikenSayi})),
                selected: _sadeceGeciken,
                onSelected: (_) => setState(() => _sadeceGeciken = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (liste.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(L.t('kira.bos'), textAlign: TextAlign.center, style: TextStyle(color: Renk.soluk)),
            ),
          for (final k in liste) _KiraSatiri(k: k, simdi: simdi),
        ],
      ),
    );
  }
}

class _Ozet extends StatelessWidget {
  const _Ozet(this.baslik, this.deger, this.renk);
  final String baslik, deger;
  final Color renk;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 150),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Renk.yuzey,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Renk.cizgi),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(baslik, style: TextStyle(fontSize: 12, color: Renk.soluk)),
        Text(deger, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: renk)),
      ],
    ),
  );
}

String durumMetni(Kira k, DateTime simdi) {
  final g = k.gecikenAylar(simdi);
  if (g.length > 1) return L.t('kira.n_ay_gecikti', {'n': g.length});
  final d = k.buAy(simdi);
  return switch (d.durum) {
    'odendi' => L.t('kira.odendi'),
    'gecikti' => L.t('kira.gecikti_gun', {'n': d.gun}),
    'bekliyor' => d.gun == 0 ? L.t('kira.bugun') : L.t('kira.gun_kaldi', {'n': d.gun}),
    _ => g.isEmpty ? '—' : L.t('kira.n_ay_gecikti', {'n': g.length}),
  };
}

class _KiraSatiri extends StatelessWidget {
  const _KiraSatiri({required this.k, required this.simdi});
  final Kira k;
  final DateTime simdi;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final m = s.mulkById(k.mulkId);
    final gec = k.gecikenAylar(simdi).isNotEmpty;
    final odendi = k.buAy(simdi).durum == 'odendi';
    return Kart(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KiraDetay(id: k.id!))),
      child: Row(
        children: [
          Avatar(k.kiraciAd.isEmpty ? '?' : k.kiraciAd, boyut: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m?.baslik ?? L.t('kira.mulk_yok'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  '${k.kiraciAd} · ${tl(k.aylik)} · ${L.t('kira.her_ay', {'n': k.odemeGunu})}',
                  style: TextStyle(fontSize: 12.5, color: Renk.soluk),
                ),
              ],
            ),
          ),
          Hap(durumMetni(k, simdi), ton: gec ? HapTonu.kirmizi : (odendi ? HapTonu.lacivert : HapTonu.notr)),
        ],
      ),
    );
  }
}

/// Bir kira sözleşmesinin ayrıntısı: aylar, artış önerisi, hatırlatma ve makbuz.
class KiraDetay extends StatelessWidget {
  const KiraDetay({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final k = s.kiralar.where((e) => e.id == id).firstOrNull;
    if (k == null) return Scaffold(appBar: AppBar());
    final simdi = DateTime.now();
    final m = s.mulkById(k.mulkId);
    final tufe = Tufe.son;
    final gec = k.gecikenAylar(simdi);
    return Scaffold(
      appBar: AppBar(
        title: Text(k.kiraciAd),
        actions: [
          IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => kiraFormu(context, kira: k)),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await confirm(context, L.t('kira.silinsin_mi'))) return;
              await s.deleteKira(k.id!);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (gec.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Renk.kirmiziAcik, borderRadius: BorderRadius.circular(14)),
              child: Text(
                L.t('kira.geciken_uyari', {'n': gec.length, 'tutar': tl(k.gecikenTutar(simdi))}),
                style: TextStyle(color: Renk.kirmizi, fontWeight: FontWeight.w700),
              ),
            ),
          KeyValue(L.t('kira.mulk'), m?.baslik ?? '—'),
          KeyValue(L.t('kira.kiraci'), [k.kiraciAd, k.kiraciTel].where((e) => e.isNotEmpty).join(' · ')),
          KeyValue(L.t('kira.aylik'), tl(k.aylik)),
          KeyValue(L.t('kira.odeme_gunu'), L.t('kira.her_ay', {'n': k.odemeGunu})),
          KeyValue(L.t('kira.depozito'), tl(k.depozito)),
          KeyValue(L.t('kira.sozlesme'), '${fmtDate(k.baslangic)} – ${k.bitis == null ? '…' : fmtDate(k.bitis!)}'),
          KeyValue(L.t('kira.artis'), fmtDate(k.artisTarihi(simdi))),
          if (tufe != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Renk.yuzey,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Renk.cizgi),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L.t('kira.oneri', {'oran': tufe.oran.toStringAsFixed(2).replaceAll('.', ',')}),
                    style: TextStyle(fontSize: 12.5, color: Renk.soluk),
                  ),
                  Text(
                    L.t('kira.en_fazla', {'tutar': tl(k.enFazlaYeniKira(tufe.oran))}),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFFA9781F)),
                  ),
                ],
              ),
            ),
          // Bu yıl ve önceki yıllar: yıl dönünce geçen yıldan kalan gecikmeler de işaretlenebilsin.
          for (var yil = simdi.year; yil >= k.baslangic.year && yil > simdi.year - 5; yil--) ...[
            SectionTitle(L.t('kira.odemeler_yil', {'yil': yil})),
            if (yil == simdi.year) Text(L.t('kira.ay_ipucu'), style: TextStyle(fontSize: 12, color: Renk.soluk)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var a = 1; a <= 12; a++)
                  if (k.kapsar(yil, a))
                    FilterChip(
                      label: Text(DateFormat.MMM(L.intlYerel).format(DateTime(yil, a))),
                      selected: k.odendi(yil, a),
                      selectedColor: const Color(0xFFDDF5EA),
                      side:
                          !k.odendi(yil, a) && gec.any((g) => g.year == yil && g.month == a)
                              ? BorderSide(color: Renk.kirmizi)
                              : null,
                      onSelected: (v) => s.kiraOdemesi(k, yil, a, v),
                    ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed:
                k.odendi(simdi.year, simdi.month) || !k.kapsar(simdi.year, simdi.month)
                    ? null
                    : () => s.kiraOdemesi(k, simdi.year, simdi.month, true),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(L.t('kira.bu_ay_odendi')),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      k.kiraciTel.trim().isEmpty
                          ? null
                          : () {
                            final metin = L.t('kira.hatirlatma_mesaji', {
                              'ad': k.kiraciAd,
                              'tutar': tl(k.aylik),
                              'gun': k.odemeGunu,
                              'danisman': s.adSoyad,
                            });
                            openUri(
                              context,
                              Uri.parse('https://wa.me/${waNumber(k.kiraciTel)}?text=${Uri.encodeComponent(metin)}'),
                            );
                          },
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(L.t('kira.hatirlat')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _makbuz(context, s, k, m),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(L.t('kira.makbuz')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _makbuz(BuildContext context, AppState s, Kira k, Mulk? m) async {
    final simdi = DateTime.now();
    // Son ödenen ay için; hiç ödeme yoksa bu ay.
    final odenen = (k.odenenler.toList()..sort());
    final ay = odenen.isEmpty ? Kira.ayOf(simdi) : odenen.last;
    try {
      final b = await KiraMakbuzu.bytes(
        kira: k,
        mulk: m,
        ay: ay,
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        tarih: simdi,
      );
      await PdfService.shareBytes(b, '${L.t('kira.makbuz_baslik')} ${k.kiraciAd} $ay');
    } catch (e) {
      if (context.mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
  }
}

/// Kira ödeme makbuzu PDF'i.
class KiraMakbuzu {
  static Future<Uint8List> bytes({
    required Kira kira,
    required Mulk? mulk,
    required String ay,
    required String danisman,
    required String ofis,
    required String telefon,
    required DateTime tarih,
  }) async {
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final kalin = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: normal, bold: kalin));
    const lacivert = PdfColor.fromInt(0xFF0B1F3A);
    pw.Widget satir(String a, String b) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 150, child: pw.Text(a, style: const pw.TextStyle(color: PdfColors.grey700))),
          pw.Expanded(child: pw.Text(b, style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
        ],
      ),
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5.landscape,
        margin: const pw.EdgeInsets.all(28),
        build:
            (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(color: lacivert, borderRadius: pw.BorderRadius.circular(6)),
                  child: pw.Text(
                    L.t('kira.makbuz_baslik').toUpperCase(),
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 16, fontWeight: pw.FontWeight.bold),
                  ),
                ),
                pw.SizedBox(height: 12),
                satir(
                  L.t('kira.mulk'),
                  [mulk?.baslik, mulk?.konum].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
                ),
                satir(L.t('kira.kiraci'), kira.kiraciAd),
                satir(L.t('kira.donem'), ay),
                satir(L.t('kira.tutar'), PdfService.tl(kira.aylik)),
                satir(L.t('kira.tarih'), fmtDate(tarih)),
                pw.Spacer(),
                pw.Divider(color: PdfColors.grey400),
                pw.Text(
                  [danisman, ofis, telefon].where((e) => e.isNotEmpty).join(' · '),
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ),
      ),
    );
    return doc.save();
  }
}

/// Kira sözleşmesi ekle / düzenle. [mulk] verilirse o mülk seçili gelir.
Future<void> kiraFormu(BuildContext context, {Kira? kira, Mulk? mulk}) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => KiraFormu(kira: kira, mulk: mulk)));

class KiraFormu extends StatefulWidget {
  const KiraFormu({super.key, this.kira, this.mulk});
  final Kira? kira;
  final Mulk? mulk;

  @override
  State<KiraFormu> createState() => _KiraFormuState();
}

class _KiraFormuState extends State<KiraFormu> with FormKoruma {
  @override
  String formIcerigi() => jsonEncode([_k.toMap(), for (final c in [_ad, _tel, _aylik, _gun, _depozito, _notlar]) c.text]);

  final _form = GlobalKey<FormState>();
  late final Kira _k;
  final _ad = TextEditingController();
  final _tel = TextEditingController();
  final _aylik = TextEditingController();
  final _gun = TextEditingController();
  final _depozito = TextEditingController();
  final _notlar = TextEditingController();

  @override
  void initState() {
    super.initState();
    _k = widget.kira == null ? Kira(mulkId: widget.mulk?.id) : Kira.fromMap(widget.kira!.toMap());
    if (widget.kira == null && widget.mulk != null && widget.mulk!.fiyat > 0 && widget.mulk!.islem == 'kiralik') {
      _k.aylik = widget.mulk!.fiyat;
    }
    _ad.text = _k.kiraciAd;
    _tel.text = _k.kiraciTel;
    _aylik.text = _k.aylik == 0 ? '' : _k.aylik.toStringAsFixed(0);
    _gun.text = '${_k.odemeGunu}';
    _depozito.text = _k.depozito == 0 ? '' : _k.depozito.toStringAsFixed(0);
    _notlar.text = _k.notlar;
  }

  @override
  void dispose() {
    for (final c in [_ad, _tel, _aylik, _gun, _depozito, _notlar]) {
      c.dispose();
    }
    super.dispose();
  }

  double _sayi(String t) => double.tryParse(latinRakam(t).replaceAll('.', '').replaceAll(',', '.').trim()) ?? 0;

  Future<void> _tarih(bool bitis) async {
    final d = await showDatePicker(
      context: context,
      initialDate:
          (bitis ? _k.bitis : _k.baslangic) ??
          DateTime(_k.baslangic.year + 1, _k.baslangic.month, _k.baslangic.day - 1),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => bitis ? _k.bitis = d : _k.baslangic = d);
  }

  Future<void> _musteriSec(AppState s) async {
    final secilen = await showModalBottomSheet<Musteri>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder:
          (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in s.musteriler)
                    ListTile(title: Text(m.ad), subtitle: Text(m.telefon), onTap: () => Navigator.pop(ctx, m)),
                ],
              ),
            ),
          ),
    );
    if (secilen == null) return;
    setState(() {
      _k.musteriId = secilen.id;
      _ad.text = secilen.ad;
      _tel.text = secilen.telefon;
    });
  }

  Future<void> _kaydet(AppState s) async {
    if (!_form.currentState!.validate()) return;
    if (_k.mulkId == null) {
      snack(context, L.t('kira.mulk_sec'));
      return;
    }
    _k
      ..kiraciAd = _ad.text.trim()
      ..kiraciTel = _tel.text.trim()
      ..aylik = _sayi(_aylik.text)
      ..odemeGunu = (int.tryParse(latinRakam(_gun.text).trim()) ?? 1).clamp(1, 31)
      ..depozito = _sayi(_depozito.text)
      ..notlar = _notlar.text.trim();
    await s.saveKira(_k);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mulkler = s.mulkler;
    return cikisiKoru(Scaffold(
      appBar: AppBar(
        title: Text(widget.kira == null ? L.t('kira.ekle') : L.t('kira.duzenle')),
        actions: [TextButton(onPressed: () => korumaliKaydet(() => _kaydet(s)), child: Text(L.t('portfolio.kaydet')))],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<int>(
              initialValue: mulkler.any((m) => m.id == _k.mulkId) ? _k.mulkId : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: L.t('kira.mulk')),
              items: [
                for (final m in mulkler)
                  DropdownMenuItem(value: m.id, child: Text(m.baslik, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _k.mulkId = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: textField(_ad, L.t('kira.kiraci'), required: true)),
                IconButton(
                  tooltip: L.t('belge.musteri_sec'),
                  icon: const Icon(Icons.person_search_outlined),
                  onPressed: () => _musteriSec(s),
                ),
              ],
            ),
            textField(_tel, L.t('belge.telefon'), keyboard: TextInputType.phone),
            textField(_aylik, L.t('kira.aylik'), number: true, suffix: '₺', required: true),
            textField(_gun, L.t('kira.odeme_gunu_alan'), number: true),
            textField(_depozito, L.t('kira.depozito'), number: true, suffix: '₺'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('kira.baslangic')),
              subtitle: Text(fmtDate(_k.baslangic)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () => _tarih(false),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(L.t('kira.bitis')),
              subtitle: Text(_k.bitis == null ? '—' : fmtDate(_k.bitis!)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () => _tarih(true),
            ),
            textField(_notlar, L.t('portfolio.notlar'), lines: 3),
          ],
        ),
      ),
    ));
  }
}
