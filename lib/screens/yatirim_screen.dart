import '../ulke.dart';
import 'dil_menusu.dart';
import '../l10n.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../services/pdf_service.dart';
import '../services/yatirim_pdf.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../yatirim.dart';
import '../tutar.dart';

/// Müşteriye gönderilecek yatırım sunumunun varsayımlarını toplar,
/// sonucu gösterir ve PDF üretir.
class YatirimScreen extends StatefulWidget {
  const YatirimScreen({super.key, required this.mulk});
  final Mulk mulk;

  @override
  State<YatirimScreen> createState() => _YatirimScreenState();
}

class _SenaryoAlan {
  _SenaryoAlan(this.anahtar);
  final String anahtar;
  /// Adı her seferinde o anki dilde (ekran ya da PDF) üretilir.
  String get ad => L.t(anahtar);
  final deger = TextEditingController();
  final kira = TextEditingController();
  void dispose() {
    deger.dispose();
    kira.dispose();
  }
}

class _YatirimScreenState extends State<YatirimScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _fiyat;
  final _kira = TextEditingController();
  final _gider = TextEditingController(text: '0');
  final _masraf = TextEditingController(text: '0');
  final _yil = TextEditingController(text: '5');
  final _alanlar = [
    _SenaryoAlan('yatirim.temkinli'),
    _SenaryoAlan('yatirim.beklenen'),
    _SenaryoAlan('yatirim.iyimser'),
  ];
  bool _isleniyor = false;

  @override
  void initState() {
    super.initState();
    _fiyat = TextEditingController(
        text: widget.mulk.fiyat > 0 ? tutarYaz(widget.mulk.fiyat) : '');
  }

  @override
  void dispose() {
    for (final c in [_fiyat, _kira, _gider, _masraf, _yil]) {
      c.dispose();
    }
    for (final a in _alanlar) {
      a.dispose();
    }
    super.dispose();
  }

  YatirimGirdi _girdi() => YatirimGirdi(
        alisFiyati: tutarOku(_fiyat.text) ?? 0,
        aylikKira: tutarOku(_kira.text) ?? 0,
        aylikGider: tutarOku(_gider.text) ?? 0,
        alisMasrafiYuzde: parseNum(_masraf.text) ?? 0,
        yil: (parseNum(_yil.text) ?? 0).round(),
      );

  List<Senaryo> _senaryolar() => [
        for (final a in _alanlar)
          Senaryo(a.ad,
              degerArtisYuzde: parseNum(a.deger.text) ?? 0,
              kiraArtisYuzde: parseNum(a.kira.text) ?? 0),
      ];

  Future<void> _pdf() async {
    if (!_form.currentState!.validate()) return;
    final s = context.read<AppState>();
    if (await pdfDiliSor(context) == null || !mounted) return;
    setState(() => _isleniyor = true);
    try {
      await L.pdfIcinCalistir(() async {
      final b = await YatirimPdf.bytes(
        mulk: widget.mulk,
        girdi: _girdi(),
        senaryolar: _senaryolar(),
        konum: FiyatKonumu.hesapla(widget.mulk, s.mulkler),
        danisman: s.adSoyad,
        ofis: s.ofis,
        telefon: s.telefon,
        tarih: DateTime.now(),
        imza: !s.isPro,
        yetkiNo: s.yetkiNo,
      );
      final baslik = widget.mulk.baslik.trim().isEmpty ? L.p('yatirim.mulk') : widget.mulk.baslik;
      await PdfService.shareBytes(b, L.p('yatirim.sunum_baslik', {'baslik': baslik}), text: widget.mulk.baslik);
      });
    } catch (e) {
      if (mounted) snack(context, L.t('yatirim.sunum_olusturulamadi', {'hata': e}));
    } finally {
      if (mounted) setState(() => _isleniyor = false);
    }
  }

  String? _zorunlu(String? v) {
    if (v == null || v.trim().isEmpty) return L.t('yatirim.zorunlu');
    if (parseNum(v) == null) return L.t('yatirim.sayi_girin');
    return null;
  }

  String? _zorunluTutar(String? v) =>
      v == null || v.trim().isEmpty ? L.t('yatirim.zorunlu') : (tutarOku(v) == null ? L.t('yatirim.sayi_girin') : null);

  Widget _alan(TextEditingController c, String etiket,
          {String? ek, bool zorunlu = true, bool para = false}) =>
      TextFormField(
        controller: c,
        inputFormatters: para ? const [TutarBicimi()] : null,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(labelText: etiket, suffixText: ek),
        validator: zorunlu ? (para ? _zorunluTutar : _zorunlu) : null,
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final g = _girdi();
    final senaryolar = _senaryolar();
    final dolu = _alanlar.every(
        (a) => parseNum(a.deger.text) != null && parseNum(a.kira.text) != null);
    final sonuclar = dolu && g.alisFiyati > 0 && g.yil >= 1
        ? [for (final sn in senaryolar) Yatirim.hesapla(g, sn)]
        : <YatirimSonuc>[];
    final konum = FiyatKonumu.hesapla(widget.mulk, s.mulkler);

    return Scaffold(
      appBar: AppBar(title: Text(L.t('yatirim.yatirim_sunumu'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Text(widget.mulk.baslik,
                style: TextStyle(color: Renk.soluk, fontSize: 14)),
            SectionTitle(L.t('yatirim.mulk_ve_kira')),
            _alan(_fiyat, L.t('yatirim.alis_fiyati'), ek: Para.simge, para: true),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _alan(_kira, L.t('yatirim.aylik_kira'), ek: Para.simge, para: true)),
              const SizedBox(width: 12),
              Expanded(child: _alan(_gider, L.t('yatirim.aylik_gider'), ek: Para.simge, para: true)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _alan(_masraf, L.t('yatirim.alim_masrafi'), ek: '%')),
              const SizedBox(width: 12),
              Expanded(child: _alan(_yil, L.t('yatirim.sure'), ek: L.t('yatirim.yil'))),
            ]),
            SectionTitle(L.t('yatirim.senaryo_varsayimlari_yillik')),
            Text(
                L.t('yatirim.rakamlari_siz_belirleyin_uygulama_'),
                style: TextStyle(color: Renk.soluk, fontSize: 13)),
            const SizedBox(height: 12),
            for (final a in _alanlar) ...[
              Text(a.ad, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: _alan(a.deger, L.t('yatirim.deger_artisi'), ek: '%')),
                const SizedBox(width: 12),
                Expanded(child: _alan(a.kira, L.t('yatirim.kira_artisi'), ek: '%')),
              ]),
              const SizedBox(height: 14),
            ],
            SectionTitle(L.t('yatirim.fiyat_konumu')),
            Kart(child: Text(konum.metin)),
            if (sonuclar.isNotEmpty) ...[
              SectionTitle(L.t('yatirim.sonuc')),
              for (var i = 0; i < sonuclar.length; i++)
                if (sonuclar[i].ok)
                  Kart(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(senaryolar[i].ad,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700, fontSize: 15))),
                          Hap(
                              sonuclar[i].toplamKazanc >= 0
                                  ? '+${sonuclar[i].toplamGetiriYuzde.toStringAsFixed(1)}%'
                                  : '${sonuclar[i].toplamGetiriYuzde.toStringAsFixed(1)}%',
                              ton: sonuclar[i].toplamKazanc >= 0
                                  ? HapTonu.lacivert
                                  : HapTonu.kirmizi),
                        ]),
                        const SizedBox(height: 8),
                        KeyValue(L.t('yatirim.son_deger'), tl(sonuclar[i].sonDeger)),
                        KeyValue(L.t('yatirim.toplam_net_kira'), tl(sonuclar[i].toplamNetKira)),
                        KeyValue(L.t('yatirim.toplam_kazanc'), tl(sonuclar[i].toplamKazanc)),
                      ],
                    ),
                  ),
            ],
            const SizedBox(height: 8),
            Text(Yatirim.yasalUyari,
                style: TextStyle(color: Renk.soluk, fontSize: 11.5, height: 1.4)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isleniyor ? null : _pdf,
              icon: _isleniyor
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(L.t('yatirim.sunumu_olustur_ve_paylas')),
            ),
          ],
        ),
      ),
    );
  }
}
