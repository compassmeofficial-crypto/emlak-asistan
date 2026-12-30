import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre_analizi.dart';
import '../disa_aktar.dart';
import '../doviz.dart';
import '../foto.dart';
import '../l10n.dart';
import '../models.dart';
import '../musteri_sunum.dart';
import '../screens/fiyat_konum_karti.dart';
import '../screens/portfolio_screen.dart' show MulkFormScreen, MulkDetailScreen, mulkleriSirala;
import '../screens/valuation_screen.dart';
import '../screens/yatirim_screen.dart';
import '../screens/kira_screen.dart';
import '../screens/toplu_mesaj_screen.dart';
import '../widgets.dart';
import 'islemler.dart';
import 'kabuk.dart';
import 'ortak.dart';
import 'ag/ag_ui.dart';
import 'ag/ofis_ui.dart';
import 'ag/ag_motor.dart';

/// Masaüstü portföy: solda tablo, sağda seçili mülkün ayrıntısı.
class MPortfoy extends StatefulWidget {
  const MPortfoy({super.key});
  @override
  State<MPortfoy> createState() => _MPortfoyState();
}

class _MPortfoyState extends State<MPortfoy> {
  String _filtre = 'tumu';
  String _sira = 'yeni';
  int _gorunum = 0; // 0 liste, 1 kart

  @override
  void initState() {
    super.initState();
    MasaustuSecim.asistanFiltre.addListener(_asistanDegisti);
  }

  @override
  void dispose() {
    MasaustuSecim.asistanFiltre.removeListener(_asistanDegisti);
    super.dispose();
  }

  void _asistanDegisti() {
    if (mounted) setState(() {});
  }

  bool _yetkiYakin(Mulk m, DateTime simdi) =>
      !m.kapandi && m.yetkiBitis != null && m.yetkiBitis!.difference(simdi).inDays <= 30;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final simdi = DateTime.now();
    final durgun = s.durgunMulkler(simdi).map((m) => m.id).toSet();
    final tumu = s.mulkler;
    final ag = context.watch<AgMotor>();
    bool uyar(Mulk m) => switch (_filtre) {
      'benim' => ag.sorumlu('mulk', m.id) == ag.ben,
      'atanmamis' => ag.sorumlu('mulk', m.id) == null,
      'anahtar' => ag.anahtarKimde(m.id) != null,
      'satilik' => m.islem == 'satilik',
      'kiralik' => m.islem == 'kiralik',
      'yetki' => _yetkiYakin(m, simdi),
      'durgun' => durgun.contains(m.id),
      _ => true,
    };
    final asistan = MasaustuSecim.asistanFiltre.value;
    final liste = tumu.where((m) => uyar(m) && (asistan?.uyar(m) ?? true)).toList();
    final esles = {for (final m in liste) m.id: s.eslesmelerMulk(m).length};
    switch (_sira) {
      case 'fiyat':
        liste.sort((a, b) => b.fiyat.compareTo(a.fiyat));
      case 'eslesen':
        liste.sort((a, b) => (esles[b.id] ?? 0).compareTo(esles[a.id] ?? 0));
      default:
        mulkleriSirala(liste, 'yeni');
    }
    final aktif = tumu.where((m) => m.durum == 'aktif').toList();
    final toplam = aktif.where((m) => m.islem == 'satilik').fold(0.0, (a, m) => a + m.fiyat);

    return ValueListenableBuilder<int?>(
      valueListenable: MasaustuSecim.mulk,
      builder: (context, seciliId, _) {
        final secili = s.mulkById(seciliId) ?? (liste.isNotEmpty ? liste.first : null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SayfaBasligi(
              L.t('main.portfoy'),
              alt: L.t('masaustu.portfoy_ozet', {'n': tumu.length, 'a': aktif.length, 'tutar': kisaTl(toplam)}),
              orta: [
                if (asistan != null)
                  Cip(
                    '${L.t('asistan.filtre_cip', {
                      'metin': [asistan.konum, if (asistan.islem.isNotEmpty) L.t('ortak.${asistan.islem}'), if (asistan.tur.isNotEmpty) mulkTurleri[asistan.tur] ?? asistan.tur].where((e) => e.isNotEmpty).join(' · '),
                    })}  ✕',
                    secili: true,
                    onTap: () => MasaustuSecim.asistanFiltre.value = null,
                  ),
                Cip(
                  '${L.t('masaustu.tumu')} ${tumu.length}',
                  secili: _filtre == 'tumu',
                  onTap: () => setState(() => _filtre = 'tumu'),
                ),
                if (ag.ofis) ...[
                  Cip(
                    '${L.t('ag.benimkiler')} ${tumu.where((m) => ag.sorumlu('mulk', m.id) == ag.ben).length}',
                    secili: _filtre == 'benim',
                    onTap: () => setState(() => _filtre = 'benim'),
                  ),
                  Cip(
                    '${L.t('ag.atanmamis')} ${tumu.where((m) => ag.sorumlu('mulk', m.id) == null).length}',
                    secili: _filtre == 'atanmamis',
                    onTap: () => setState(() => _filtre = 'atanmamis'),
                  ),
                  Cip(
                    '${L.t('ofis.anahtar_disarida')} ${tumu.where((m) => ag.anahtarKimde(m.id) != null).length}',
                    secili: _filtre == 'anahtar',
                    onTap: () => setState(() => _filtre = 'anahtar'),
                  ),
                ],
                Cip(
                  '${L.t('portfolio.satilik')} ${tumu.where((m) => m.islem == 'satilik').length}',
                  secili: _filtre == 'satilik',
                  onTap: () => setState(() => _filtre = 'satilik'),
                ),
                Cip(
                  '${L.t('portfolio.kiralik')} ${tumu.where((m) => m.islem == 'kiralik').length}',
                  secili: _filtre == 'kiralik',
                  onTap: () => setState(() => _filtre = 'kiralik'),
                ),
                Cip(
                  '${L.t('masaustu.yetki_yaklasan')} ${tumu.where((m) => _yetkiYakin(m, simdi)).length}',
                  secili: _filtre == 'yetki',
                  onTap: () => setState(() => _filtre = 'yetki'),
                ),
                Cip(
                  '${L.t('masaustu.durgun', {'g': AppState.durgunGun})} ${durgun.length}',
                  secili: _filtre == 'durgun',
                  onTap: () => setState(() => _filtre = 'durgun'),
                ),
                if (ag.yetkili('disa_aktar'))
                  Cip(
                    L.t('masaustu.excel_aktar'),
                    renk: MR.yesil,
                    onTap: () async {
                      try {
                        await DisaAktar.paylas(s);
                      } catch (e) {
                        if (context.mounted) snack(context, L.t('portfolio.paylasilamadi', {'hata': e}));
                      }
                    },
                  ),
              ],
              sag: [
                Bolmeli(
                  secenekler: [L.t('masaustu.liste'), L.t('masaustu.kart'), L.t('masaustu.harita')],
                  secili: _gorunum,
                  onSec: (i) => i == 2 ? MasaustuKabuk.git(context, MS.harita) : setState(() => _gorunum = i),
                ),
                AltinDugme('+ ${L.t('arac.yeni_mulk')}', onTap: () => masaustuAc(context, const MulkFormScreen())),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 13,
                    child: Panel(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              SolukYazi(L.t('masaustu.sirala'), boyut: 12.5),
                              const SizedBox(width: 8),
                              Cip(
                                L.t('masaustu.yeni_eklenen'),
                                secili: _sira == 'yeni',
                                onTap: () => setState(() => _sira = 'yeni'),
                              ),
                              const SizedBox(width: 6),
                              Cip(
                                L.t('masaustu.fiyat'),
                                secili: _sira == 'fiyat',
                                onTap: () => setState(() => _sira = 'fiyat'),
                              ),
                              const SizedBox(width: 6),
                              Cip(
                                L.t('masaustu.eslesen'),
                                secili: _sira == 'eslesen',
                                onTap: () => setState(() => _sira = 'eslesen'),
                              ),
                              const Spacer(),
                              Flexible(child: SolukYazi(L.t('masaustu.tablo_ipucu'), boyut: 12)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child:
                                liste.isEmpty
                                    ? Bosluk(L.t('masaustu.mulk_yok'), ikon: Icons.home_work_outlined)
                                    : _gorunum == 0
                                    ? MulkTablosu(liste: liste, esles: esles, seciliId: secili?.id, simdi: simdi)
                                    : _MulkIzgara(liste: liste, seciliId: secili?.id),
                          ),
                          const SizedBox(height: 8),
                          SolukYazi(L.t('masaustu.n_mulk', {'n': liste.length}), boyut: 12),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 8,
                    child: Panel(
                      vurgu: true,
                      padding: const EdgeInsets.all(14),
                      child:
                          secili == null
                              ? Bosluk(L.t('masaustu.mulk_sec'), ikon: Icons.touch_app_outlined)
                              : MulkAyrinti(key: ValueKey(secili.id), m: secili),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Portföy tablosu (Bugün sayfasında kısa hâli de kullanılır).
class MulkTablosu extends StatelessWidget {
  const MulkTablosu({
    super.key,
    required this.liste,
    required this.esles,
    required this.seciliId,
    required this.simdi,
    this.kisa = false,
    this.onSec,
  });
  final List<Mulk> liste;
  final Map<int?, int> esles;
  final int? seciliId;
  final DateTime simdi;
  final bool kisa;
  final ValueChanged<Mulk>? onSec;

  @override
  Widget build(BuildContext context) {
    const baslikStil = TextStyle(fontSize: 11.5, color: MR.soluk, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    Widget hucre(String t, {int flex = 1, TextAlign hiza = TextAlign.left, TextStyle? stil}) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          t,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: hiza,
          style: stil ?? const TextStyle(fontSize: 13, color: MR.ikincil),
        ),
      ),
    );
    // Dar yerde konum sütunu kalkar ki fiyat okunur kalsın.
    return LayoutBuilder(
      builder: (context, k) {
        final konum = !kisa || k.maxWidth >= 480;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: MR.cizgi))),
              child: Row(
                children: [
                  hucre(L.t('masaustu.mulk').toUpperCase(), flex: kisa ? 9 : 8, stil: baslikStil),
                  if (!kisa) hucre(L.t('masaustu.tur').toUpperCase(), flex: 3, stil: baslikStil),
                  if (konum) hucre(L.t('masaustu.konum').toUpperCase(), flex: kisa ? 5 : 5, stil: baslikStil),
                  if (!kisa) hucre('M²', flex: 2, hiza: TextAlign.right, stil: baslikStil),
                  if (!kisa) hucre(L.t('masaustu.oda').toUpperCase(), flex: 2, stil: baslikStil),
                  hucre(
                    L.t('masaustu.fiyat').toUpperCase(),
                    flex: kisa ? 5 : 4,
                    hiza: TextAlign.right,
                    stil: baslikStil,
                  ),
                  if (!kisa) hucre('₺/M²', flex: 3, hiza: TextAlign.right, stil: baslikStil),
                  hucre(L.t('masaustu.durum').toUpperCase(), flex: 3, stil: baslikStil),
                  hucre(
                    kisa ? L.t('masaustu.eslesen').toUpperCase() : L.t('masaustu.yetki_bitisi').toUpperCase(),
                    flex: 3,
                    hiza: kisa ? TextAlign.right : TextAlign.left,
                    stil: baslikStil,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: liste.length,
                itemExtent: kisa ? 42 : 50,
                itemBuilder: (context, i) {
                  final m = liste[i];
                  final sec = m.id == seciliId;
                  final yetki = m.yetkiBitis;
                  final yakin = yetki != null && !m.kapandi && yetki.difference(simdi).inDays <= 30;
                  final n = esles[m.id] ?? 0;
                  return Material(
                    color: sec ? Colors.white.withValues(alpha: 0.07) : Colors.transparent,
                    child: InkWell(
                      onTap: () => onSec != null ? onSec!(m) : MasaustuSecim.mulk.value = m.id,
                      onDoubleTap: () => kilitliAc(context, 'mulk', m.id, MulkFormScreen(mulk: m)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: sec ? MR.altin : Colors.transparent, width: 3),
                            bottom: const BorderSide(color: MR.cizgi),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: kisa ? 9 : 8,
                              child: Row(
                                children: [
                                  _Kucuk(m, boyut: kisa ? 26 : 30),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.baslik,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                        if (!kisa)
                                          Text(
                                            L.t('masaustu.n_eslesen', {'n': n}),
                                            style: const TextStyle(fontSize: 11, color: MR.soluk),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!kisa) hucre(mulkTurleri[m.tur] ?? m.tur, flex: 3),
                            if (konum) hucre([m.ilce, m.il].where((e) => e.isNotEmpty).join(', '), flex: 5),
                            if (!kisa) hucre(m.m2 > 0 ? m.m2.toStringAsFixed(0) : '—', flex: 2, hiza: TextAlign.right),
                            if (!kisa) hucre(m.yapili && m.oda > 0 ? '${m.oda}' : '—', flex: 2),
                            // Fiyat kesilmez, sığmazsa küçülür.
                            Expanded(
                              flex: kisa ? 5 : 4,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Text(
                                    fiyatMetni(m),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: sec ? MR.altin : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (!kisa)
                              hucre(
                                m.m2 > 0 && m.fiyat > 0 ? L.sayi(m.fiyat / m.m2, 0) : '—',
                                flex: 3,
                                hiza: TextAlign.right,
                                stil: const TextStyle(fontSize: 12.5, color: MR.soluk),
                              ),
                            Expanded(
                              flex: 3,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Rozet.durum(m.durum),
                              ),
                            ),
                            kisa
                                ? hucre(
                                  '$n',
                                  flex: 3,
                                  hiza: TextAlign.right,
                                  stil: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: n > 0 ? MR.mavi : MR.soluk,
                                  ),
                                )
                                : hucre(
                                  yetki == null || m.kapandi ? '—' : tarihKisa(yetki),
                                  flex: 3,
                                  stil: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: yakin ? FontWeight.w800 : FontWeight.w400,
                                    color: yakin ? MR.kirmizi : MR.ikincil,
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Fotoğrafı varsa küçük fotoğraf, yoksa renkli kare.
class _Kucuk extends StatelessWidget {
  const _Kucuk(this.m, {this.boyut = 30});
  final Mulk m;
  final double boyut;
  @override
  Widget build(BuildContext context) =>
      m.fotolar.isEmpty
          ? MulkKare(m, boyut: boyut)
          : ClipRRect(
            borderRadius: BorderRadius.circular(boyut * 0.28),
            child: MulkFoto(m.fotolar.first.ad, genislik: boyut, yukseklik: boyut, onizleme: true),
          );
}

class _MulkIzgara extends StatelessWidget {
  const _MulkIzgara({required this.liste, required this.seciliId});
  final List<Mulk> liste;
  final int? seciliId;
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 280,
        mainAxisExtent: 250,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: liste.length,
      itemBuilder: (context, i) {
        final m = liste[i];
        final sec = m.id == seciliId;
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => MasaustuSecim.mulk.value = m.id,
          onDoubleTap: () => kilitliAc(context, 'mulk', m.id, MulkFormScreen(mulk: m)),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: sec ? MR.altin : const Color(0x14FFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child:
                      m.fotolar.isEmpty
                          ? DecoratedBox(
                            decoration: BoxDecoration(gradient: renkGradyan(m.id ?? m.baslik)),
                            child: const Icon(Icons.home_work_outlined, color: Colors.white70, size: 36),
                          )
                          : MulkFoto(m.fotolar.first.ad, onizleme: true),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.baslik,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      Text(
                        m.konum,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: MR.soluk),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              fiyatMetni(m),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, color: MR.altin),
                            ),
                          ),
                          Rozet.durum(m.durum),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Sağ paneldeki mülk ayrıntısı: Genel, Analiz, İşlemler, Müşteriler.
class MulkAyrinti extends StatefulWidget {
  const MulkAyrinti({super.key, required this.m});
  final Mulk m;
  @override
  State<MulkAyrinti> createState() => _MulkAyrintiState();
}

class _MulkAyrintiState extends State<MulkAyrinti> {
  int _sekme = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = widget.m;
    final eslesmeler = s.eslesmelerMulk(m);
    final ag = context.watch<AgMotor>();
    final sekmeler = [
      L.t('tab.genel'),
      L.t('tab.analiz'),
      L.t('tab.islemler'),
      L.t('tab.musteriler_n', {'n': eslesmeler.length}),
      if (ag.ofis) L.t('ag.dosyalar'),
      if (ag.ofis) L.t('ag.kim_ne_yapti'),
    ];
    if (_sekme >= sekmeler.length) _sekme = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KilitSeridi(tablo: 'mulk', id: m.id),
        if (ag.ofis)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SorumluSecici(tablo: 'mulk', kayit: m.id, kayitAdi: m.baslik),
            ),
          ),
        AnahtarSatiri(mulk: m.id),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < sekmeler.length; i++)
              Cip(sekmeler[i], secili: _sekme == i, onTap: () => setState(() => _sekme = i)),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: switch (_sekme) {
            0 => _Genel(m: m),
            1 => ListView(children: [FiyatKonumKarti(mulk: m), CevreKarti(m)]),
            2 => _Islemler(m: m),
            4 => ListView(children: [KayitDosyalari(tablo: 'mulk', kayit: m.id!)]),
            5 => ListView(children: [KayitGecmisi(tablo: 'mulk', kayit: m.id!)]),
            _ =>
              eslesmeler.isEmpty
                  ? Bosluk(L.t('masaustu.eslesme_yok'), ikon: Icons.group_off_outlined)
                  : ListView(
                    children: [
                      for (final r in eslesmeler)
                        if (s.musteriById(r.talep.musteriId) case final k?)
                          _EslesmeSatiri(
                            baslik: k.ad,
                            alt: r.reasons.take(2).join(' · '),
                            skor: r.score,
                            onGonder: () => musteriyeSunum(context, s, m, k),
                            onTap: () {
                              MasaustuSecim.musteri.value = k.id;
                              MasaustuKabuk.git(context, MS.musteriler);
                            },
                          ),
                    ],
                  ),
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: AltinDugme(L.t('masaustu.qr_tabela'), onTap: () => MulkIslem.tabela(context, s, m))),
            const SizedBox(width: 8),
            Expanded(child: CizgiDugme(L.t('masaustu.sozlesme'), onTap: () => MulkIslem.sozlesme(context, m))),
            const SizedBox(width: 8),
            Expanded(
              child: CizgiDugme(L.t('masaustu.sahip_raporu'), onTap: () => MulkIslem.sahipRaporu(context, s, m)),
            ),
            const SizedBox(width: 8),
            Expanded(child: CizgiDugme(L.t('masaustu.sunum_pdf'), onTap: () => MulkIslem.sunumPdf(context, s, m))),
          ],
        ),
        if ((m.islem == 'kiralik' || m.durum == 'kiralandi') && AgMotor.ornek.yetkili('kira') ||
            !m.kapandi && eslesmeler.isNotEmpty && AgMotor.ornek.yetkili('toplu_mesaj')) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              if ((m.islem == 'kiralik' || m.durum == 'kiralandi') && AgMotor.ornek.yetkili('kira'))
                Expanded(
                  child: CizgiDugme(
                    L.t('kira.baslik'),
                    onTap: () {
                      final k = s.kiraOfMulk(m.id);
                      k == null ? masaustuAc(context, KiraFormu(mulk: m)) : masaustuAc(context, KiraDetay(id: k.id!));
                    },
                  ),
                ),
              if ((m.islem == 'kiralik' || m.durum == 'kiralandi') &&
                  AgMotor.ornek.yetkili('kira') &&
                  !m.kapandi &&
                  eslesmeler.isNotEmpty &&
                  AgMotor.ornek.yetkili('toplu_mesaj'))
                const SizedBox(width: 8),
              if (!m.kapandi && eslesmeler.isNotEmpty && AgMotor.ornek.yetkili('toplu_mesaj'))
                Expanded(
                  child: CizgiDugme(L.t('toplu.uyanlara'), onTap: () => masaustuAc(context, TopluMesajScreen(mulk: m))),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _EslesmeSatiri extends StatelessWidget {
  const _EslesmeSatiri({
    required this.baslik,
    required this.alt,
    required this.skor,
    required this.onGonder,
    this.onTap,
    this.kare,
  });
  final String baslik, alt;
  final int skor;
  final VoidCallback onGonder;
  final VoidCallback? onTap;
  final Widget? kare;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              kare ?? Avatar(baslik, boyut: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      baslik,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 13.5),
                    ),
                    if (alt.isNotEmpty) SolukYazi(alt, boyut: 11.5),
                  ],
                ),
              ),
              Text('%$skor', style: const TextStyle(color: MR.mavi, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(width: 10),
              TextButton(
                onPressed: onGonder,
                child: const Text('WhatsApp', style: TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Eşleşen mülk satırı (müşteri sayfası da kullanır).
Widget eslesenMulkSatiri(BuildContext context, AppState s, Mulk m, Musteri k, int skor) => _EslesmeSatiri(
  baslik: m.baslik,
  alt: '${m.ilce} · ${kisaTl(m.fiyat)}',
  skor: skor,
  kare: _Kucuk(m, boyut: 34),
  onGonder: () => musteriyeSunum(context, s, m, k),
  onTap: () {
    MasaustuSecim.mulk.value = m.id;
    MasaustuKabuk.git(context, MS.portfoy);
  },
);

class _Genel extends StatelessWidget {
  const _Genel({required this.m});
  final Mulk m;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sahip = s.musteriById(m.sahipMusteriId);
    final altin = m.islem == 'satilik' ? Doviz.altinKarsilik(m.fiyat) : null;
    final usd = Doviz.karsilik(m.fiyat, kod: 'USD');
    final cevre = CevreAnalizi.sonuc(m);
    String varYok(bool b) => b ? L.t('widgets.var') : L.t('widgets.yok');
    final kutular = <(String, String)>[
      (L.t('masaustu.brut_alan'), m.m2 > 0 ? '${m.m2.toStringAsFixed(0)} m²' : '—'),
      if (m.yapili) (L.t('masaustu.oda'), m.oda > 0 ? '${m.oda}' : '—'),
      if (m.yapili) (L.t('masaustu.kat'), m.toplamKat == null ? '${m.kat}' : '${m.kat} / ${m.toplamKat}'),
      if (m.yapili) (L.t('masaustu.bina_yasi'), '${m.binaYasi}'),
      if (m.yapili) (L.t('masaustu.asansor_otopark'), '${varYok(m.asansor)} / ${varYok(m.otopark)}'),
      (L.t('masaustu.ada_parsel'), m.ada.isEmpty && m.parsel.isEmpty ? '—' : '${m.ada} / ${m.parsel}'),
      (L.t('masaustu.yetki_bitisi'), m.yetkiBitis == null ? '—' : tarihKisa(m.yetkiBitis!)),
      (L.t('masaustu.sahibi'), sahip?.ad ?? '—'),
    ];
    return ListView(
      children: [
        SizedBox(
          height: 190,
          child:
              m.fotolar.isEmpty
                  ? Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(colors: [Color(0xFF1B3A6B), Color(0xFF13305E)]),
                    ),
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: () => kilitliAc(context, 'mulk', m.id, MulkFormScreen(mulk: m)),
                      icon: const Icon(Icons.add_a_photo_outlined, color: MR.ikincil),
                      label: Text(L.t('masaustu.foto_ekle'), style: const TextStyle(color: MR.ikincil)),
                    ),
                  )
                  : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 2,
                        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: MulkFoto(m.fotolar.first.ad)),
                      ),
                      if (m.fotolar.length > 1) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 1; i < 3 && i < m.fotolar.length; i++) ...[
                                if (i > 1) const SizedBox(height: 8),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: MulkFoto(m.fotolar[i].ad, onizleme: true),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
        ),
        const SizedBox(height: 12),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(m.baslik, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
            Rozet(m.islem == 'kiralik' ? L.t('portfolio.kiralik') : L.t('portfolio.satilik'), MR.altin, MR.lacivert),
            if (m.durum != 'aktif') Rozet.durum(m.durum),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Text(fiyatMetni(m), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: MR.altin)),
            if (altin != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  altin,
                  style: const TextStyle(color: MR.altin, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            if (usd != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  usd,
                  style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        if (m.konum.isNotEmpty) SolukYazi(m.konum, boyut: 12.5),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, k) {
            final w = (k.maxWidth - 24) / 4;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final b in kutular) SizedBox(width: w, child: BilgiKutu(b.$1, b.$2))],
            );
          },
        ),
        if (cevre != null) ...[const SizedBox(height: 12), CevreSayilari(cevre)],
        if (m.notlar.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(m.notlar, style: const TextStyle(color: MR.ikincil, fontSize: 13)),
          ),
        ],
      ],
    );
  }
}

/// Çevre analizindeki beş kategorinin sayısı, renkli kutularda.
class CevreSayilari extends StatelessWidget {
  const CevreSayilari(this.sonuc, {super.key});
  final Map<String, CevreOgesi> sonuc;

  static const renkler = {
    'okul': (Color(0xFF1E3A6E), Color(0xFF93C5FD)),
    'saglik': (Color(0xFF4A2235), Color(0xFFFDA4AF)),
    'eczane': (Color(0xFF123F3A), Color(0xFF6EE7B7)),
    'market': (Color(0xFF3B3324), Color(0xFFFDE68A)),
    'ulasim': (Color(0xFF2B2A5E), Color(0xFFC4B5FD)),
  };

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final k in CevreAnalizi.kategoriler)
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: renkler[k]!.$1, borderRadius: BorderRadius.circular(10)),
            child: Column(
              children: [
                Text(
                  '${sonuc[k]?.sayi ?? 0}',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: renkler[k]!.$2),
                ),
                Text(
                  CevreAnalizi.ad(k),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: MR.ikincil),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _Islemler extends StatelessWidget {
  const _Islemler({required this.m});
  final Mulk m;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    Widget oge(IconData ikon, Color renk, String ad, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: CircleAvatar(backgroundColor: renk, child: Icon(ikon, color: Colors.white, size: 20)),
          title: Text(ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          trailing: const Icon(Icons.chevron_right_rounded, color: MR.soluk),
          onTap: onTap,
        ),
      ),
    );
    return ListView(
      children: [
        oge(
          Icons.edit_outlined,
          const Color(0xFF2F7BEA),
          L.t('masaustu.duzenle'),
          () => kilitliAc(context, 'mulk', m.id, MulkFormScreen(mulk: m)),
        ),
        oge(
          Icons.analytics_outlined,
          const Color(0xFF14A7C9),
          L.t('tools.hizli_degerleme'),
          () => masaustuAc(context, ValuationScreen(mulk: m)),
        ),
        oge(
          Icons.trending_up_rounded,
          const Color(0xFFDB2777),
          L.t('masaustu.yatirim_sunumu'),
          () => masaustuAc(context, YatirimScreen(mulk: m)),
        ),
        oge(
          Icons.chat_outlined,
          const Color(0xFF16A34A),
          L.t('portfolio.ilan_metnini_paylas_whatsapp'),
          () => MulkIslem.ilanMetni(context, s, m),
        ),
        oge(
          Icons.open_in_new_rounded,
          const Color(0xFF5B6B82),
          L.t('masaustu.tum_ayrinti'),
          () => masaustuAc(context, MulkDetailScreen(id: m.id!)),
        ),
      ],
    );
  }
}
