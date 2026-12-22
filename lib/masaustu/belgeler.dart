import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../belgeler.dart';
import '../l10n.dart';
import '../models.dart';
import '../screens/portfolio_screen.dart' show MulkFormScreen;
import '../screens/yatirim_screen.dart';
import '../sozlesmeler.dart';
import '../widgets.dart' show snack;
import 'islemler.dart';
import 'kabuk.dart';
import 'ortak.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart';
import 'ag/ag_ui.dart';

class _Tur {
  const _Tur(this.id, this.ikon, this.renk);
  final String id;
  final IconData ikon;
  final Color renk;

  String get ad => switch (id) {
    'kira' => L.t('soz.kira'),
    'kapora' => L.t('soz.kapora'),
    'teslim' => L.t('soz.teslim'),
    'yer' => L.t('belge.yer_gosterme'),
    'yetki' => L.t('belge.yetki_sozlesmesi'),
    'tabela' => L.t('tabela.buton'),
    'rapor' => L.t('rapor.buton'),
    'sunum' => L.t('masaustu.sunum_pdf'),
    _ => L.t('masaustu.yatirim_sunumu'),
  };
  String get aciklama => L.t('masaustu.belge_$id');
}

const _turler = [
  _Tur('kira', Icons.key_outlined, Color(0xFFF59E0B)),
  _Tur('kapora', Icons.request_quote_outlined, Color(0xFF8B5CF6)),
  _Tur('teslim', Icons.inventory_2_outlined, Color(0xFF06B6D4)),
  _Tur('yer', Icons.visibility_outlined, Color(0xFF3B82F6)),
  _Tur('yetki', Icons.verified_user_outlined, Color(0xFF10B981)),
  _Tur('tabela', Icons.qr_code_2_rounded, Color(0xFFDC2626)),
  _Tur('rapor', Icons.summarize_outlined, Color(0xFF16A34A)),
  _Tur('sunum', Icons.picture_as_pdf_outlined, Color(0xFFEAB308)),
  _Tur('yatirim', Icons.trending_up_rounded, Color(0xFFDB2777)),
];

/// Masaüstü belgeler: tür listesi, mülk bilgileriyle dolan önizleme ve hazırlama.
class MBelgeler extends StatefulWidget {
  const MBelgeler({super.key});
  @override
  State<MBelgeler> createState() => _MBelgelerState();
}

class _MBelgelerState extends State<MBelgeler> {
  String _tur = 'kira';
  int? _mulkId;

  Future<void> _hazirla(AppState s, Mulk m) async {
    final gerek = switch (_tur) {
      'kira' || 'kapora' || 'teslim' => Yetki.sozlesme,
      'yer' || 'yetki' => Yetki.belgeler,
      _ => null,
    };
    if (gerek != null && !AgMotor.ornek.yetkili(gerek)) {
      snack(context, L.t('ag.yetki_yok'));
      return;
    }
    switch (_tur) {
      case 'kira':
        await masaustuAc(context, SozlesmeEkrani(tur: SozlesmeTuru.kira, mulk: m));
      case 'kapora':
        await masaustuAc(context, SozlesmeEkrani(tur: SozlesmeTuru.kapora, mulk: m));
      case 'teslim':
        await masaustuAc(context, SozlesmeEkrani(tur: SozlesmeTuru.teslim, mulk: m));
      case 'yer':
        await masaustuAc(context, BelgeEkrani(tur: BelgeTuru.yerGosterme, mulk: m));
      case 'yetki':
        await masaustuAc(context, BelgeEkrani(tur: BelgeTuru.yetkiSozlesmesi, mulk: m));
      case 'tabela':
        await MulkIslem.tabela(context, s, m);
      case 'rapor':
        await MulkIslem.sahipRaporu(context, s, m);
      case 'sunum':
        await MulkIslem.sunumPdf(context, s, m);
      default:
        await masaustuAc(context, YatirimScreen(mulk: m));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mulkler = s.mulkler.where((m) => !m.kapandi).toList();
    final m =
        s.mulkById(_mulkId) ?? s.mulkById(MasaustuSecim.mulk.value) ?? (mulkler.isNotEmpty ? mulkler.first : null);
    final tur = _turler.firstWhere((t) => t.id == _tur);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(
          L.t('masaustu.belgeler'),
          alt: L.t('masaustu.belgeler_alt'),
          sag: [
            SolukYazi('${L.t('masaustu.mulk')}:', boyut: 13),
            if (mulkler.isNotEmpty)
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x2EFFFFFF)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: m?.id,
                    dropdownColor: const Color(0xFF13284A),
                    style: const TextStyle(
                      fontFamily: 'DejaVu',
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    iconEnabledColor: Colors.white,
                    items: [
                      for (final x in mulkler)
                        DropdownMenuItem(
                          value: x.id,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(x.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _mulkId = v),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 330,
                child: Panel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PanelBaslik(L.t('masaustu.belge_turleri'), altBosluk: 10),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final t in _turler)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Material(
                                  color: t.id == _tur ? const Color(0xFF1A3157) : Colors.white.withValues(alpha: 0.04),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(color: t.id == _tur ? MR.altin : const Color(0x14FFFFFF)),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _tur = t.id),
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: t.renk,
                                              borderRadius: BorderRadius.circular(9),
                                            ),
                                            child: Icon(t.ikon, color: Colors.white, size: 19),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  t.ad,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                                SolukYazi(t.aciklama, boyut: 11.5),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A1A30),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0x14FFFFFF)),
                  ),
                  padding: const EdgeInsets.all(18),
                  child:
                      m == null
                          ? Bosluk(L.t('masaustu.mulk_yok'), ikon: Icons.home_work_outlined)
                          : Center(child: AspectRatio(aspectRatio: 210 / 297, child: _Kagit(tur: tur, m: m))),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 330,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Panel(
                        padding: const EdgeInsets.all(16),
                        child: m == null ? const SizedBox.shrink() : _Bilgiler(m: m),
                      ),
                    ),
                    const SizedBox(height: 14),
                    AltinDugme(
                      L.t('masaustu.belgeyi_hazirla'),
                      yukseklik: 46,
                      onTap: m == null ? null : () => _hazirla(s, m),
                    ),
                    const SizedBox(height: 8),
                    CizgiDugme(
                      L.t('masaustu.mulku_duzenle'),
                      yukseklik: 44,
                      onTap: m == null ? null : () => kilitliAc(context, 'mulk', m.id, MulkFormScreen(mulk: m)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bilgiler extends StatelessWidget {
  const _Bilgiler({required this.m});
  final Mulk m;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sahip = s.musteriById(m.sahipMusteriId);
    Widget alan(String e, String d) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(e, style: const TextStyle(fontSize: 12, color: MR.soluk)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Text(
              d.isEmpty ? '—' : d,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelBaslik(L.t('masaustu.bilgiler'), altBosluk: 4),
        SolukYazi(L.t('masaustu.otomatik_dolar'), boyut: 11.5),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              alan(L.t('belge.pdf_tasinmaz'), m.baslik),
              alan(L.t('belge.pdf_adres'), m.konum),
              alan(L.t('belge.pdf_bedel'), fiyatMetni(m)),
              alan(
                L.t('belge.pdf_sahip'),
                [sahip?.ad, sahip?.telefon].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
              ),
              alan(L.t('belge.pdf_danisman'), [s.adSoyad, s.ofis].where((e) => e.isNotEmpty).join(' · ')),
              alan(L.t('belge.pdf_yetki_no'), s.yetkiNo),
            ],
          ),
        ),
        SolukYazi(L.t('masaustu.belge_notu'), boyut: 11.5),
      ],
    );
  }
}

/// Kâğıt görünümlü önizleme: seçili belgenin başlığı ve otomatik dolan bilgiler.
class _Kagit extends StatelessWidget {
  const _Kagit({required this.tur, required this.m});
  final _Tur tur;
  final Mulk m;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sahip = s.musteriById(m.sahipMusteriId);
    const koyu = Color(0xFF111827);
    const gri = Color(0xFF4B5563);
    Widget blok(String baslik, List<(String, String)> satirlar) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFD1D5DB)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(baslik, style: const TextStyle(fontWeight: FontWeight.w800, color: koyu, fontSize: 11)),
          const SizedBox(height: 4),
          for (final r in satirlar)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  SizedBox(width: 120, child: Text(r.$1, style: const TextStyle(fontSize: 10, color: gri))),
                  Expanded(
                    child: Text(
                      r.$2.isEmpty ? '……………………' : r.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: koyu),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    final (baslik, sol, sag, metin) = switch (tur.id) {
      'kira' => (L.t('soz.kira'), L.t('soz.kiraya_veren'), L.t('soz.kiraci'), L.t('soz.metin_kira')),
      'kapora' => (L.t('soz.kapora'), L.t('soz.satici'), L.t('soz.alici'), L.t('soz.metin_kapora')),
      'teslim' => (L.t('soz.teslim'), L.t('soz.teslim_eden'), L.t('soz.teslim_alan'), L.t('soz.metin_teslim')),
      'yer' => (
        L.t('belge.pdf_yer_baslik'),
        L.t('belge.pdf_sahip'),
        L.t('belge.pdf_musteri'),
        L.t('belge.pdf_yer_metin'),
      ),
      'yetki' => (
        L.t('belge.pdf_yetki_baslik'),
        L.t('belge.pdf_sahip'),
        L.t('belge.pdf_danisman'),
        L.t('belge.pdf_yetki_metin'),
      ),
      _ => (tur.ad, '', '', tur.aciklama),
    };
    final sozlesme = const ['kira', 'kapora', 'teslim', 'yer', 'yetki'].contains(tur.id);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 12))],
      ),
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                baslik.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.5, color: koyu),
              ),
              Text(
                '${L.t('belge.pdf_tarih')}: ${tarihKisa(DateTime.now())}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: gri),
              ),
              const SizedBox(height: 14),
              blok(L.t('belge.pdf_isletme'), [
                (L.t('belge.pdf_isletme'), s.ofis),
                (L.t('belge.pdf_yetki_no'), s.yetkiNo),
                (L.t('belge.pdf_danisman'), s.adSoyad),
              ]),
              if (sozlesme) ...[
                blok(sol, [(L.t('belge.pdf_ad'), sahip?.ad ?? ''), (L.t('masaustu.telefon'), sahip?.telefon ?? '')]),
                if (tur.id != 'yetki')
                  blok(sag, [(L.t('belge.pdf_ad'), ''), (L.t('belge.pdf_tc'), ''), (L.t('masaustu.telefon'), '')]),
              ],
              blok(L.t('belge.pdf_tasinmaz'), [
                (L.t('belge.pdf_tasinmaz'), m.baslik),
                (L.t('belge.pdf_adres'), m.konum),
                (L.t('belge.pdf_ada_parsel'), m.ada.isEmpty && m.parsel.isEmpty ? '' : '${m.ada} / ${m.parsel}'),
                (L.t('belge.pdf_bedel'), fiyatMetni(m)),
              ]),
              const SizedBox(height: 4),
              Text(metin, style: const TextStyle(fontSize: 9.5, color: koyu, height: 1.45)),
              const SizedBox(height: 26),
              if (sozlesme)
                Row(
                  children: [
                    for (final ad in [sol, if (tur.id != 'yetki') sag, L.t('belge.pdf_danisman')])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ad, style: const TextStyle(fontSize: 9.5, color: gri)),
                              const SizedBox(height: 24),
                              Container(height: 1, color: const Color(0xFF9CA3AF)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
