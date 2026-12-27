import 'dart:typed_data';
import 'ulke.dart';
import 'kesif.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'belgeler.dart' show ImzaPenceresi;
import 'l10n.dart';
import 'models.dart';
import 'screens/dil_menusu.dart' show pdfDiliSor;
import 'services/pdf_service.dart';
import 'theme.dart';
import 'widgets.dart';
import 'tutar.dart';

/// Kira sözleşmesi, kapora / satış ön protokolü ve teslim tutanağı.
enum SozlesmeTuru { kira, kapora, teslim }

String sozlesmeAdi(SozlesmeTuru t, {bool pdf = false}) {
  final k = 'soz.${t.name}';
  return pdf ? L.p(k) : L.t(k);
}

/// Mülk detayındaki "Sözleşmeler" düğmesi: türü seçtirip formu açar.
Future<void> sozlesmeSec(BuildContext context, Mulk m) async {
  final t = await showModalBottomSheet<SozlesmeTuru>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (tur, simge) in const [
          (SozlesmeTuru.kira, Icons.key_outlined),
          (SozlesmeTuru.kapora, Icons.request_quote_outlined),
          (SozlesmeTuru.teslim, Icons.inventory_2_outlined),
        ])
          ListTile(
            leading: Icon(simge),
            title: Text(sozlesmeAdi(tur)),
            onTap: () => Navigator.pop(ctx, tur),
          ),
      ]),
    ),
  );
  if (t == null || !context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => SozlesmeEkrani(tur: t, mulk: m)));
}

class _Taraf {
  final ad = TextEditingController();
  final tc = TextEditingController();
  final tel = TextEditingController();
  final adres = TextEditingController();
  Uint8List? imza;
  void dispose() {
    for (final c in [ad, tc, tel, adres]) {
      c.dispose();
    }
  }
}

/// Sözleşme formu: iki taraf, şartlar, üç imza; PDF olarak paylaşılır. Hiçbir bilgi kaydedilmez.
class SozlesmeEkrani extends StatefulWidget {
  const SozlesmeEkrani({super.key, required this.tur, required this.mulk});
  final SozlesmeTuru tur;
  final Mulk mulk;

  @override
  State<SozlesmeEkrani> createState() => _SozlesmeEkraniState();
}

class _SozlesmeEkraniState extends State<SozlesmeEkrani> {
  final _form = GlobalKey<FormState>();
  final _a = _Taraf(), _b = _Taraf();
  // Fiyat yalnızca türü uyuyorsa dolar: kiralık mülkün kirası kira sözleşmesine, satılığın bedeli
  // kaporaya (satılık fiyatı aylık kira olarak yazılmasın).
  late final _tutar1 = TextEditingController(
      text: widget.mulk.fiyat > 0 &&
              ((widget.tur == SozlesmeTuru.kira && widget.mulk.islem == 'kiralik') ||
                  (widget.tur == SozlesmeTuru.kapora && widget.mulk.islem != 'kiralik'))
          ? tutarYaz(widget.mulk.fiyat)
          : '');
  final _tutar2 = TextEditingController();
  final _sureAy = TextEditingController(text: '12');
  final _odemeGunu = TextEditingController(text: '1');
  final _elektrik = TextEditingController();
  final _su = TextEditingController();
  final _dogalgaz = TextEditingController();
  final _anahtar = TextEditingController();
  final _demirbas = TextEditingController();
  late DateTime _tarih =
      widget.tur == SozlesmeTuru.kapora ? DateTime.now().add(const Duration(days: 30)) : DateTime.now();
  Uint8List? _imzaDanisman;
  bool _isleniyor = false;

  SozlesmeTuru get _t => widget.tur;
  String get _aEtiket => switch (_t) {
        SozlesmeTuru.kira => 'soz.kiraya_veren',
        SozlesmeTuru.kapora => 'soz.satici',
        SozlesmeTuru.teslim => 'soz.teslim_eden',
      };
  String get _bEtiket => switch (_t) {
        SozlesmeTuru.kira => 'soz.kiraci',
        SozlesmeTuru.kapora => 'soz.alici',
        SozlesmeTuru.teslim => 'soz.teslim_alan',
      };
  String get _tarihEtiket => switch (_t) {
        SozlesmeTuru.kira => 'soz.baslangic',
        SozlesmeTuru.kapora => 'soz.tapu_son',
        SozlesmeTuru.teslim => 'soz.teslim_tarihi',
      };

  @override
  void initState() {
    super.initState();
    final sahip = context.read<AppState>().musteriById(widget.mulk.sahipMusteriId);
    if (sahip != null) {
      _a.ad.text = sahip.ad;
      _a.tel.text = sahip.telefon;
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    for (final c in [_tutar1, _tutar2, _sureAy, _odemeGunu, _elektrik, _su, _dogalgaz, _anahtar, _demirbas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _musteriSec(AppState s, _Taraf t) async {
    final m = await showModalBottomSheet<Musteri>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(shrinkWrap: true, children: [
        for (final k in s.musteriler)
          ListTile(
            title: Text(k.ad),
            subtitle: k.telefon.isEmpty ? null : Text(k.telefon),
            onTap: () => Navigator.pop(ctx, k),
          ),
      ]),
    );
    if (m == null) return;
    setState(() {
      t.ad.text = m.ad;
      t.tel.text = m.telefon;
    });
  }

  Future<Uint8List?> _imzala(String baslik) =>
      showDialog<Uint8List>(context: context, builder: (_) => ImzaPenceresi(baslik: baslik));

  /// PDF'teki şartlar satırları (etiket anahtarı, değer).
  List<(String, String)> _sartlar() {
    String para(TextEditingController c) {
      final v = tutarOku(c.text);
      return v == null || v <= 0 ? '' : PdfService.tl(v);
    }

    final l = <(String, String)>[];
    void ekle(String k, String v) {
      if (v.trim().isNotEmpty) l.add((k, v.trim()));
    }

    switch (_t) {
      case SozlesmeTuru.kira:
        ekle('soz.aylik_kira', para(_tutar1));
        ekle('soz.depozito', para(_tutar2));
        ekle('soz.baslangic', fmtDate(_tarih));
        ekle('soz.sure_ay', _sureAy.text);
        ekle('soz.odeme_gunu', _odemeGunu.text);
      case SozlesmeTuru.kapora:
        ekle('soz.satis_bedeli', para(_tutar1));
        ekle('soz.kapora_tutari', para(_tutar2));
        ekle('soz.tapu_son', fmtDate(_tarih));
      case SozlesmeTuru.teslim:
        ekle('soz.teslim_tarihi', fmtDate(_tarih));
        ekle('soz.elektrik', _elektrik.text);
        ekle('soz.su', _su.text);
        ekle('soz.dogalgaz', _dogalgaz.text);
        ekle('soz.anahtar', _anahtar.text);
        ekle('soz.demirbas', _demirbas.text);
    }
    return l;
  }

  Future<void> _pdf(AppState s) async {
    if (!_form.currentState!.validate()) return;
    if (await pdfDiliSor(context) == null || !mounted) return;
    setState(() => _isleniyor = true);
    try {
      await L.pdfIcinCalistir(() async {
        final b = await _bytes(s);
        await PdfService.shareBytes(b, '${sozlesmeAdi(_t, pdf: true)} ${widget.mulk.baslik}',
            text: sozlesmeAdi(_t, pdf: true));
        await kesifIsaretle(s, 'sozlesme');
      });
    } catch (e) {
      if (mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
    if (mounted) setState(() => _isleniyor = false);
  }

  Future<Uint8List> _bytes(AppState s) async {
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final kalin = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: normal, bold: kalin));
    final m = widget.mulk;

    pw.Widget satir(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(
                width: 140,
                child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 10))),
            pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
          ]),
        );
    pw.Widget bolum(String baslik, List<pw.Widget> icerik) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
              borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(baslik, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
            pw.SizedBox(height: 4),
            ...icerik,
          ]),
        );
    pw.Widget taraf(String baslik, _Taraf t) => bolum(baslik, [
          satir(L.p('belge.pdf_ad'), t.ad.text.trim()),
          if (t.tc.text.trim().isNotEmpty) satir(L.p('belge.pdf_tc'), t.tc.text.trim()),
          if (t.tel.text.trim().isNotEmpty) satir(L.p('belge.telefon'), t.tel.text.trim()),
          if (t.adres.text.trim().isNotEmpty) satir(L.p('belge.pdf_adres'), t.adres.text.trim()),
        ]);
    pw.Widget imza(String etiket, String ad, Uint8List? b) => pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(etiket, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 56,
              alignment: pw.Alignment.centerLeft,
              child: b == null ? pw.SizedBox() : pw.Image(pw.MemoryImage(b), height: 54),
            ),
            pw.Container(height: 0.6, color: PdfColors.grey600),
            pw.SizedBox(height: 3),
            pw.Text(ad, style: const pw.TextStyle(fontSize: 9)),
          ]),
        );

    final simdi = DateTime.now();
    final adaParsel = [m.ada, m.parsel].where((e) => e.isNotEmpty).join(' / ');
    final adres = [m.sokak, m.konum].where((e) => e.trim().isNotEmpty).join(', ');
    final danisman = s.adSoyad.isEmpty ? s.ofis : s.adSoyad;

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (ctx) => [
        pw.Center(
          child: pw.Text(sozlesmeAdi(_t, pdf: true).toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
            child: pw.Text('${L.p('belge.pdf_tarih')}: ${fmtDate(simdi)}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))),
        if (s.ofis.isNotEmpty || s.adSoyad.isNotEmpty)
          bolum(L.p('belge.pdf_isletme'), [
            if (s.ofis.isNotEmpty) satir(L.p('belge.pdf_isletme'), s.ofis),
            if (s.yetkiNo.isNotEmpty) satir(L.p('belge.pdf_yetki_no'), s.yetkiNo),
            if (s.adSoyad.isNotEmpty) satir(L.p('belge.pdf_danisman'), s.adSoyad),
            if (s.telefon.isNotEmpty) satir(L.p('belge.telefon'), s.telefon),
          ]),
        taraf(L.p(_aEtiket), _a),
        taraf(L.p(_bEtiket), _b),
        bolum(L.p('belge.pdf_tasinmaz'), [
          satir(L.p('belge.pdf_tasinmaz'), m.baslik),
          satir(L.p('belge.pdf_nitelik'), mulkTurleri[m.tur] ?? m.tur),
          if (adres.isNotEmpty) satir(L.p('belge.pdf_adres'), adres),
          if (adaParsel.isNotEmpty) satir(L.p('belge.pdf_ada_parsel'), adaParsel),
          if (m.m2 > 0) satir('m²', m.m2.toStringAsFixed(0)),
        ]),
        bolum(L.p('soz.sartlar'), [for (final (k, v) in _sartlar()) satir(L.p(k), v)]),
        pw.SizedBox(height: 12),
        pw.Text(L.p('soz.metin_${_t.name}'), style: const pw.TextStyle(fontSize: 10, lineSpacing: 2)),
        pw.SizedBox(height: 26),
        pw.Row(children: [
          imza(L.p(_aEtiket), _a.ad.text.trim(), _a.imza),
          pw.SizedBox(width: 18),
          imza(L.p(_bEtiket), _b.ad.text.trim(), _b.imza),
          pw.SizedBox(width: 18),
          imza(L.p('belge.pdf_danisman'), danisman, _imzaDanisman),
        ]),
      ],
    ));
    return doc.save();
  }

  Widget _imzaSatiri(String etiket, Uint8List? imza, ValueChanged<Uint8List> kaydet) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(imza == null ? Icons.draw_outlined : Icons.check_circle,
            color: imza == null ? Renk.soluk : Renk.lacivert),
        title: Text(etiket),
        subtitle: imza == null ? null : Text(L.t('belge.imzalandi')),
        trailing: OutlinedButton(
          onPressed: () async {
            final b = await _imzala(etiket);
            if (b != null) setState(() => kaydet(b));
          },
          child: Text(L.t('belge.imza_at')),
        ),
      );

  List<Widget> _tarafAlanlari(AppState s, String etiket, _Taraf t) => [
        SectionTitle(L.t(etiket)),
        if (s.musteriler.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _musteriSec(s, t),
              icon: const Icon(Icons.person_search_outlined),
              label: Text(L.t('belge.musteri_sec')),
            ),
          ),
        textField(t.ad, L.t('belge.pdf_ad'),
            validator: (v) => (v ?? '').trim().isEmpty ? L.t('belge.ad_gerekli') : null),
        textField(t.tc, L.t('belge.tc'), keyboard: TextInputType.number),
        textField(t.tel, L.t('belge.telefon'), keyboard: TextInputType.phone),
        textField(t.adres, L.t('belge.adres')),
      ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = widget.mulk;
    return Scaffold(
      appBar: AppBar(title: Text(sozlesmeAdi(_t))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(L.t('belge.sablon_uyari'), style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
            const SizedBox(height: 12),
            KeyValue(L.t('belge.pdf_tasinmaz'), m.baslik),
            if (m.konum.isNotEmpty) KeyValue(L.t('belge.pdf_adres'), m.konum),
            ..._tarafAlanlari(s, _aEtiket, _a),
            ..._tarafAlanlari(s, _bEtiket, _b),
            SectionTitle(L.t('soz.sartlar')),
            if (_t == SozlesmeTuru.kira) ...[
              textField(_tutar1, L.t('soz.aylik_kira'), para: true, suffix: Para.simge),
              textField(_tutar2, L.t('soz.depozito'), para: true, suffix: Para.simge),
              textField(_sureAy, L.t('soz.sure_ay'), keyboard: TextInputType.number),
              textField(_odemeGunu, L.t('soz.odeme_gunu'), keyboard: TextInputType.number),
            ],
            if (_t == SozlesmeTuru.kapora) ...[
              textField(_tutar1, L.t('soz.satis_bedeli'), para: true, suffix: Para.simge),
              textField(_tutar2, L.t('soz.kapora_tutari'), para: true, suffix: Para.simge),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(L.t(_tarihEtiket)),
              subtitle: Text(fmtDate(_tarih)),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _tarih,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (d != null) setState(() => _tarih = d);
              },
            ),
            if (_t == SozlesmeTuru.teslim) ...[
              textField(_elektrik, L.t('soz.elektrik')),
              textField(_su, L.t('soz.su')),
              textField(_dogalgaz, L.t('soz.dogalgaz')),
              textField(_anahtar, L.t('soz.anahtar'), keyboard: TextInputType.number),
              textField(_demirbas, L.t('soz.demirbas')),
            ],
            const Divider(height: 24),
            _imzaSatiri(L.t(_aEtiket), _a.imza, (b) => _a.imza = b),
            _imzaSatiri(L.t(_bEtiket), _b.imza, (b) => _b.imza = b),
            _imzaSatiri(L.t('belge.imza_danisman'), _imzaDanisman, (b) => _imzaDanisman = b),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isleniyor ? null : () => _pdf(s),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(L.t('belge.pdf_olustur')),
            ),
          ],
        ),
      ),
    );
  }
}
