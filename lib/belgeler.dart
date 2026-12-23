import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'masaustu_kaydet.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/dil_menusu.dart' show pdfDiliSor;
import 'services/pdf_service.dart';
import 'theme.dart';
import 'widgets.dart';

/// Emlakçının müşteriye imzalattığı belgeler.
enum BelgeTuru { yerGosterme, yetkiSozlesmesi }

/// Yer gösterme belgesi ve yetki sözleşmesi: formu doldur, ekranda imzalat, PDF paylaş.
/// Hiçbir bilgi (T.C. no, imza) veritabanına yazılmaz; yalnızca PDF'e girer.
class BelgeEkrani extends StatefulWidget {
  const BelgeEkrani({super.key, required this.tur, required this.mulk});
  final BelgeTuru tur;
  final Mulk mulk;

  @override
  State<BelgeEkrani> createState() => _BelgeEkraniState();
}

class _BelgeEkraniState extends State<BelgeEkrani> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _tc = TextEditingController();
  final _tel = TextEditingController();
  final _adres = TextEditingController();
  late final _hizmet = TextEditingController(
      text: widget.mulk.islem == 'kiralik' ? L.t('belge.hizmet_kira') : L.t('belge.hizmet_satis'));
  late final _bedel = TextEditingController(
      text: widget.mulk.fiyat > 0 ? widget.mulk.fiyat.toStringAsFixed(0) : '');
  late DateTime _bitis = widget.mulk.yetkiBitis ?? DateTime.now().add(const Duration(days: 90));
  bool _munhasir = false;
  Uint8List? _imzaKarsi, _imzaDanisman;
  bool _isleniyor = false;

  bool get _yer => widget.tur == BelgeTuru.yerGosterme;

  @override
  void initState() {
    super.initState();
    if (!_yer) {
      final sahip = context.read<AppState>().musteriById(widget.mulk.sahipMusteriId);
      if (sahip != null) {
        _ad.text = sahip.ad;
        _tel.text = sahip.telefon;
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_ad, _tc, _tel, _adres, _hizmet, _bedel]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _musteriSec(AppState s) async {
    final m = await showModalBottomSheet<Musteri>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          for (final k in s.musteriler)
            ListTile(
              title: Text(k.ad),
              subtitle: k.telefon.isEmpty ? null : Text(k.telefon),
              onTap: () => Navigator.pop(ctx, k),
            ),
        ],
      ),
    );
    if (m == null) return;
    setState(() {
      _ad.text = m.ad;
      _tel.text = m.telefon;
    });
  }

  Future<void> _imzala(bool danisman) async {
    final b = await showDialog<Uint8List>(
      context: context,
      builder: (_) => ImzaPenceresi(
          baslik: danisman
              ? L.t('belge.imza_danisman')
              : (_yer ? L.t('belge.imza_musteri') : L.t('belge.imza_sahip'))),
    );
    if (b == null) return;
    setState(() {
      if (danisman) {
        _imzaDanisman = b;
      } else {
        _imzaKarsi = b;
      }
    });
  }

  Future<void> _pdf(AppState s) async {
    if (!_form.currentState!.validate()) return;
    if (await pdfDiliSor(context) == null || !mounted) return;
    setState(() => _isleniyor = true);
    try {
      await L.pdfIcinCalistir(() async {
        final b = await BelgePdf.bytes(
          tur: widget.tur,
          mulk: widget.mulk,
          karsiAd: _ad.text.trim(),
          karsiTc: _tc.text.trim(),
          karsiTel: _tel.text.trim(),
          karsiAdres: _adres.text.trim(),
          hizmet: _hizmet.text.trim(),
          bedel: parseNum(_bedel.text),
          bitis: _bitis,
          munhasir: _munhasir,
          danisman: s.adSoyad,
          ofis: s.ofis,
          telefon: s.telefon,
          yetkiNo: s.yetkiNo,
          imzaKarsi: _imzaKarsi,
          imzaDanisman: _imzaDanisman,
          tarih: DateTime.now(),
        );
        final ad = _yer ? L.p('belge.pdf_yer_baslik') : L.p('belge.pdf_yetki_baslik');
        await PdfService.shareBytes(b, '$ad ${widget.mulk.baslik}', text: ad);
      });
    } catch (e) {
      if (mounted) snack(context, L.t('portfolio.pdf_olusturulamadi', {'hata': e}));
    }
    if (mounted) setState(() => _isleniyor = false);
  }

  Widget _imzaSatiri(String etiket, Uint8List? imza, bool danisman) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(imza == null ? Icons.draw_outlined : Icons.check_circle,
            color: imza == null ? Renk.soluk : Renk.lacivert),
        title: Text(etiket),
        subtitle: imza == null ? null : Text(L.t('belge.imzalandi')),
        trailing: OutlinedButton(
            onPressed: () => _imzala(danisman), child: Text(L.t('belge.imza_at'))),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = widget.mulk;
    return Scaffold(
      appBar: AppBar(
          title: Text(_yer ? L.t('belge.yer_gosterme') : L.t('belge.yetki_sozlesmesi'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(L.t('belge.sablon_uyari'), style: TextStyle(color: Renk.soluk, fontSize: 12.5)),
            const SizedBox(height: 12),
            KeyValue(L.t('belge.pdf_tasinmaz'), m.baslik),
            if (m.konum.isNotEmpty) KeyValue(L.t('belge.pdf_adres'), m.konum),
            const SizedBox(height: 12),
            if (_yer && s.musteriler.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _musteriSec(s),
                  icon: const Icon(Icons.person_search_outlined),
                  label: Text(L.t('belge.musteri_sec')),
                ),
              ),
            textField(_ad, _yer ? L.t('belge.musteri_ad') : L.t('belge.sahip_ad'),
                validator: (v) => (v ?? '').trim().isEmpty ? L.t('belge.ad_gerekli') : null),
            textField(_tc, L.t('belge.tc'), keyboard: TextInputType.number),
            textField(_tel, L.t('belge.telefon'), keyboard: TextInputType.phone),
            if (!_yer) textField(_adres, L.t('belge.adres')),
            if (!_yer) textField(_bedel, L.t('belge.istenen_bedel'), number: true, suffix: '₺'),
            textField(_hizmet, L.t('belge.hizmet_bedeli')),
            if (!_yer) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(L.t('belge.yetki_bitis')),
                subtitle: Text(fmtDate(_bitis)),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _bitis,
                    // Süresi geçmiş yetki yenilenirken eski tarih de açılabilsin.
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                  );
                  if (d != null) setState(() => _bitis = d);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _munhasir,
                onChanged: (v) => setState(() => _munhasir = v),
                title: Text(L.t('belge.munhasir')),
              ),
            ],
            const Divider(height: 24),
            _imzaSatiri(_yer ? L.t('belge.imza_musteri') : L.t('belge.imza_sahip'), _imzaKarsi, false),
            _imzaSatiri(L.t('belge.imza_danisman'), _imzaDanisman, true),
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

/// Parmakla imza alanı; "Tamam" PNG baytlarını döner.
class ImzaPenceresi extends StatefulWidget {
  const ImzaPenceresi({super.key, required this.baslik});
  final String baslik;

  @override
  State<ImzaPenceresi> createState() => _ImzaPenceresiState();
}

class _ImzaPenceresiState extends State<ImzaPenceresi> {
  final _cizgiler = <List<Offset>>[];
  Size _boyut = Size.zero;

  Future<void> _bitir() async {
    if (_cizgiler.isEmpty || _boyut.isEmpty) return;
    const olcek = 2.0;
    final kayit = ui.PictureRecorder();
    final c = Canvas(kayit)..scale(olcek);
    _ImzaRessami(_cizgiler, Colors.black).paint(c, _boyut);
    final resim = await kayit
        .endRecording()
        .toImage((_boyut.width * olcek).round(), (_boyut.height * olcek).round());
    final b = await resim.toByteData(format: ui.ImageByteFormat.png);
    resim.dispose();
    if (mounted && b != null) Navigator.pop(context, b.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.baslik),
      content: SizedBox(
        // Masaüstünde fareyle atılan imza için daha geniş alan.
        width: MasaustuKaydet.gerekli ? 560 : 320,
        height: MasaustuKaydet.gerekli ? 240 : 180,
        child: LayoutBuilder(builder: (context, k) {
          _boyut = k.biggest;
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.black26),
            ),
            // Ham işaretçi olayları: fare, dokunmatik ekran ve kalem aynı şekilde çizer;
            // üstteki pencere ya da sayfa hareketleri imzayı yutamaz.
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (d) => setState(() => _cizgiler.add([d.localPosition])),
              onPointerMove: (d) {
                if (_cizgiler.isEmpty || d.buttons == 0) return;
                setState(() => _cizgiler.last.add(d.localPosition));
              },
              child: CustomPaint(
                painter: _ImzaRessami(_cizgiler, Colors.black),
                child: _cizgiler.isEmpty
                    ? Center(
                        child: Text(L.t('belge.imza_buraya'),
                            style: const TextStyle(color: Colors.black38)))
                    : const SizedBox.expand(),
              ),
            ),
          );
        }),
      ),
      actions: [
        TextButton(
            onPressed: () => setState(_cizgiler.clear), child: Text(L.t('belge.imza_temizle'))),
        FilledButton(onPressed: _bitir, child: Text(L.t('belge.imza_tamam'))),
      ],
    );
  }
}

class _ImzaRessami extends CustomPainter {
  _ImzaRessami(this.cizgiler, this.renk);
  final List<List<Offset>> cizgiler;
  final Color renk;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = renk
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final c in cizgiler) {
      if (c.length == 1) {
        canvas.drawCircle(c.first, 1.3, p..style = PaintingStyle.fill);
        p.style = PaintingStyle.stroke;
        continue;
      }
      final yol = Path()..moveTo(c.first.dx, c.first.dy);
      for (final o in c.skip(1)) {
        yol.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(yol, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// Belgelerin PDF'i. Metinler PDF dilinde ([L.p]) yazılır.
class BelgePdf {
  static Future<Uint8List> bytes({
    required BelgeTuru tur,
    required Mulk mulk,
    required String karsiAd,
    required String karsiTc,
    required String karsiTel,
    required String karsiAdres,
    required String hizmet,
    required double? bedel,
    required DateTime bitis,
    required bool munhasir,
    required String danisman,
    required String ofis,
    required String telefon,
    required String yetkiNo,
    required Uint8List? imzaKarsi,
    required Uint8List? imzaDanisman,
    required DateTime tarih,
  }) async {
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final kalin = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: normal, bold: kalin));
    final yer = tur == BelgeTuru.yerGosterme;

    pw.Widget satir(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(
                width: 130,
                child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 10))),
            pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 10))),
          ]),
        );
    pw.Widget bolum(String baslik, List<pw.Widget> icerik) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 12),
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
    pw.Widget imza(String etiket, String ad, Uint8List? b) => pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(etiket, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 60,
              alignment: pw.Alignment.centerLeft,
              child: b == null ? pw.SizedBox() : pw.Image(pw.MemoryImage(b), height: 58),
            ),
            pw.Container(height: 0.6, color: PdfColors.grey600),
            pw.SizedBox(height: 3),
            pw.Text(ad, style: const pw.TextStyle(fontSize: 10)),
          ]),
        );

    final tarihMetni = fmtDate(tarih);
    final adaParsel = [mulk.ada, mulk.parsel].where((e) => e.isNotEmpty).join(' / ');
    final nitelik = '${mulkTurleri[mulk.tur] ?? mulk.tur} · ${mulk.islem == 'kiralik' ? L.p('pdf_service.kiralik') : L.p('pdf_service.satilik')}';
    final adres = [mulk.sokak, mulk.konum].where((e) => e.trim().isNotEmpty).join(', ');

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (ctx) => [
        pw.Center(
          child: pw.Text(yer ? L.p('belge.pdf_yer_baslik') : L.p('belge.pdf_yetki_baslik'),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 4),
        pw.Center(
            child: pw.Text('${L.p('belge.pdf_tarih')}: $tarihMetni',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))),
        bolum(L.p('belge.pdf_isletme'), [
          if (ofis.isNotEmpty) satir(L.p('belge.pdf_isletme'), ofis),
          if (yetkiNo.isNotEmpty) satir(L.p('belge.pdf_yetki_no'), yetkiNo),
          if (danisman.isNotEmpty) satir(L.p('belge.pdf_danisman'), danisman),
          if (telefon.isNotEmpty) satir(L.p('belge.telefon'), telefon),
        ]),
        bolum(yer ? L.p('belge.pdf_musteri') : L.p('belge.pdf_sahip'), [
          satir(L.p('belge.pdf_ad'), karsiAd),
          if (karsiTc.isNotEmpty) satir(L.p('belge.pdf_tc'), karsiTc),
          if (karsiTel.isNotEmpty) satir(L.p('belge.telefon'), karsiTel),
          if (karsiAdres.isNotEmpty) satir(L.p('belge.pdf_adres'), karsiAdres),
        ]),
        bolum(L.p('belge.pdf_tasinmaz'), [
          satir(L.p('belge.pdf_tasinmaz'), mulk.baslik),
          satir(L.p('belge.pdf_nitelik'), nitelik),
          if (adres.isNotEmpty) satir(L.p('belge.pdf_adres'), adres),
          if (adaParsel.isNotEmpty) satir(L.p('belge.pdf_ada_parsel'), adaParsel),
          if (mulk.m2 > 0) satir('m²', mulk.m2.toStringAsFixed(0)),
          if (!yer && bedel != null && bedel > 0) satir(L.p('belge.pdf_bedel'), PdfService.tl(bedel)),
          if (hizmet.isNotEmpty) satir(L.p('belge.pdf_hizmet'), hizmet),
          if (!yer) satir(L.p('belge.pdf_sure'), '$tarihMetni – ${fmtDate(bitis)}'),
          if (!yer) pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2.5),
              child: pw.Text(munhasir ? L.p('belge.pdf_munhasir_evet') : L.p('belge.pdf_munhasir_hayir'),
                  style: const pw.TextStyle(fontSize: 10))),
        ]),
        pw.SizedBox(height: 14),
        pw.Text(yer ? L.p('belge.pdf_yer_metin') : L.p('belge.pdf_yetki_metin'),
            style: const pw.TextStyle(fontSize: 10, lineSpacing: 2)),
        pw.SizedBox(height: 28),
        pw.Row(children: [
          imza(yer ? L.p('belge.pdf_musteri') : L.p('belge.pdf_sahip'), karsiAd, imzaKarsi),
          pw.SizedBox(width: 30),
          imza(L.p('belge.pdf_danisman'), danisman.isEmpty ? ofis : danisman, imzaDanisman),
        ]),
      ],
    ));
    return doc.save();
  }
}
