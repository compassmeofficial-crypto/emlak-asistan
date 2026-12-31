import 'dart:math';
import '../gunluk.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../cevre_analizi.dart';
import '../disa_aktar.dart';
import '../doviz.dart';
import '../foto.dart';
import '../geri_bildirim.dart';
import '../l10n.dart';
import '../models.dart';
import '../musteri_sunum.dart';
import '../rota.dart';
import '../screens/ana_kart.dart' show KurPaneli;
import '../screens/portfolio_screen.dart' show MulkFormScreen, mulkleriSirala;
import '../widgets.dart';
import 'ajanda.dart' show randevuAc, randevuRengi;
import 'gelir.dart';
import 'islemler.dart';
import 'kabuk.dart';
import 'ortak.dart';
import 'portfoy.dart';
import 'ag/ag_motor.dart';
import 'aura/tur_hedef.dart';

/// Masaüstü Bugün: karşılama, özet kutuları, portföy, öne çıkan mülk, günün planı, komisyon,
/// harita ve tahsilat tek ekranda.
class MBugun extends StatelessWidget {
  const MBugun({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final gelirGorur = AgMotor.ornek.yetkili('gelir');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 186,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 12, child: TurHedef('kurlar', child: _Karsilama(s: s))),
              const SizedBox(width: 14),
              Expanded(flex: 10, child: _Kutular(s: s)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          flex: 33,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 7, child: TurHedef('portfoy', child: _PortfoyOzeti(s: s))),
              const SizedBox(width: 14),
              Expanded(flex: 5, child: TurHedef('one_cikan', child: _OneCikan(s: s))),
              const SizedBox(width: 14),
              SizedBox(width: 340, child: TurHedef('ajanda', child: _GununPlani(s: s))),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          flex: 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (gelirGorur) ...[Expanded(flex: 5, child: _KomisyonGrafigi(s: s)), const SizedBox(width: 14)],
              Expanded(flex: 7, child: TurHedef('harita', child: _MiniHarita(s: s))),
              if (gelirGorur) ...[const SizedBox(width: 14), SizedBox(width: 340, child: _Tahsilat(s: s))],
            ],
          ),
        ),
      ],
    );
  }
}

class _Karsilama extends StatefulWidget {
  const _Karsilama({required this.s});
  final AppState s;
  @override
  State<_Karsilama> createState() => _KarsilamaState();
}

class _KarsilamaState extends State<_Karsilama> {
  Timer? _t;
  int _logoTik = 0;
  DateTime _sonTik = DateTime(0);
  DateTime _simdi = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _simdi = DateTime.now()));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1F3A), Color(0xFF13305E), Color(0xFF0B1F3A)],
        ),
        border: Border.all(color: const Color(0x4DE9B94E)),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 30, offset: Offset(0, 10))],
      ),
      child: LayoutBuilder(
        builder: (context, k) {
          // Dar ekranda (1366 gibi) saat ve logo küçülür, ortadaki yazılara yer kalır.
          final dar = k.maxWidth < 590;
          return Row(
            children: [
              SizedBox(
                width: dar ? 104 : 148,
                height: dar ? 104 : 148,
                child: CustomPaint(painter: AnalogSaat(_simdi)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.modul('kur_paneli')) ...[
                      const _CanliBaslik(),
                      const SizedBox(height: 8),
                      const KurPaneli(),
                      const SizedBox(height: 12),
                    ],
                    // Uzun yazılı dillerde (Rusça, Almanca) satır sayısı artınca kesilmez, sığacak kadar küçülür.
                    Flexible(
                      child: LayoutBuilder(
                        builder:
                            (_, k) => FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: SizedBox(width: k.maxWidth, child: _GununOzeti(s: s)),
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              // Logoya 7 kez art arda tıklanınca gizli günlük penceresi açılır.
              if (k.maxWidth >= 540) ...[
                const SizedBox(width: 14),
                GestureDetector(
                  key: const ValueKey('logo-gunluk'),
                  onTap: () {
                    final simdi = DateTime.now();
                    _logoTik = simdi.difference(_sonTik).inSeconds < 2 ? _logoTik + 1 : 1;
                    _sonTik = simdi;
                    if (_logoTik >= 7) {
                      _logoTik = 0;
                      gunlukPenceresiAc(context);
                    }
                  },
                  child: Image.asset(
                    'assets/logo/amblem_ikon.png',
                    height: dar ? 84 : 140,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Tek satırda kalan yazı; sığmazsa kesilmeden küçülür.
class _TekSatir extends StatelessWidget {
  const _TekSatir(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child);
}

class _Kutular extends StatelessWidget {
  const _Kutular({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final kom = Komisyon(s);
    final aktif = s.mulkler.where((m) => m.durum == 'aktif').length;
    final buAyEklenen =
        s.mulkler.where((m) => m.olusturma.year == simdi.year && m.olusturma.month == simdi.month).length;
    final bekleyen = s.musteriler.where((k) => k.id != null && s.eslesmelerMusteri(k.id!).isNotEmpty).length;
    final buAyTahsil = kom.isler
        .where((m) => kom.tarih(m).year == simdi.year && kom.tarih(m).month == simdi.month)
        .fold(0.0, (a, m) => a + kom.tahsil(m));
    final alacak = kom.alacaklar.fold(0.0, (a, m) => a + kom.kalan(m));
    final bitecek =
        s.mulkler
            .where((m) => !m.kapandi && m.yetkiBitis != null && m.yetkiBitis!.difference(simdi).inDays <= 30)
            .length;
    // Son 8 ayın birikimli sayıları (küçük çizgiler için).
    List<double> birikim(Iterable<DateTime> tarihler) => [
      for (var i = 7; i >= 0; i--)
        tarihler.where((t) => t.isBefore(DateTime(simdi.year, simdi.month - i + 1, 1))).length.toDouble(),
    ];
    final aylikTahsil = [
      for (var i = 7; i >= 0; i--)
        kom.isler
            .where((m) {
              final t = kom.tarih(m), a = DateTime(simdi.year, simdi.month - i, 1);
              return t.year == a.year && t.month == a.month;
            })
            .fold(0.0, (x, m) => x + kom.tahsil(m)),
    ];
    Widget kutu(String baslik, String deger, String alt, Color renk, IconData ikon, List<double> cizgi, int sayfa) =>
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => MasaustuKabuk.git(context, sayfa),
            child: Panel(
              padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: _TekSatir(SolukYazi(baslik, boyut: 12.5, renk: MR.ikincil))),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: renk.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Icon(ikon, size: 13, color: renk),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        child: Text(
                          deger,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Kivrim(cizgi, renk: renk, yukseklik: 26)),
                    ],
                  ),
                  _TekSatir(SolukYazi(alt, boyut: 11.5, renk: renk, kalin: true)),
                ],
              ),
            ),
          ),
        );
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              kutu(
                L.t('masaustu.aktif_mulk'),
                '$aktif',
                L.t('masaustu.bu_ay_n', {'n': buAyEklenen}),
                const Color(0xFF2DD4BF),
                Icons.home_outlined,
                birikim(s.mulkler.map((m) => m.olusturma)),
                MS.portfoy,
              ),
              const SizedBox(width: 12),
              kutu(
                L.t('main.musteriler'),
                '${s.musteriler.length}',
                L.t('masaustu.n_eslesme_bekliyor', {'n': bekleyen}),
                MR.mor,
                Icons.person_outline_rounded,
                birikim(s.musteriler.map((k) => k.olusturma)),
                MS.musteriler,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            children: [
              if (AgMotor.ornek.yetkili('gelir')) ...[
                kutu(
                  L.t('masaustu.bu_ay_tahsil'),
                  kisaTl(buAyTahsil),
                  L.t('masaustu.alacak_n', {'t': kisaTl(alacak)}),
                  MR.altin,
                  Icons.payments_outlined,
                  aylikTahsil,
                  MS.gelir,
                ),
                const SizedBox(width: 12),
              ],
              kutu(
                L.t('masaustu.yetkisi_bitecek'),
                '$bitecek',
                L.t('masaustu.otuz_gun'),
                MR.kirmizi,
                Icons.hourglass_bottom_rounded,
                const [],
                MS.portfoy,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PortfoyOzeti extends StatefulWidget {
  const _PortfoyOzeti({required this.s});
  final AppState s;
  @override
  State<_PortfoyOzeti> createState() => _PortfoyOzetiState();
}

class _PortfoyOzetiState extends State<_PortfoyOzeti> {
  String _filtre = 'tumu';

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final aktif = s.mulkler.where((m) => !m.kapandi).toList();
    final liste = [
      for (final m in aktif)
        if (_filtre == 'tumu' || m.islem == _filtre) m,
    ];
    mulkleriSirala(liste, 'yeni');
    final esles = {for (final m in liste) m.id: s.eslesmelerMulk(m).length};
    final firsatlar = <(Mulk, Musteri, int)>[];
    for (final m in aktif) {
      for (final r in s.eslesmelerMulk(m)) {
        final k = s.musteriById(r.talep.musteriId);
        if (k != null) firsatlar.add((m, k, r.score));
      }
    }
    firsatlar.sort((a, b) => b.$3.compareTo(a.$3));
    return LayoutBuilder(
      builder:
          (context, kisit) => Panel(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Dar yerde başlık bölünmez, süzgeçler alt satıra iner.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      L.t('main.portfoy'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Cip(
                          '${L.t('masaustu.tumu')} ${aktif.length}',
                          secili: _filtre == 'tumu',
                          onTap: () => setState(() => _filtre = 'tumu'),
                        ),
                        Cip(
                          '${L.t('portfolio.satilik')} ${aktif.where((m) => m.islem == 'satilik').length}',
                          secili: _filtre == 'satilik',
                          onTap: () => setState(() => _filtre = 'satilik'),
                        ),
                        Cip(
                          '${L.t('portfolio.kiralik')} ${aktif.where((m) => m.islem == 'kiralik').length}',
                          secili: _filtre == 'kiralik',
                          onTap: () => setState(() => _filtre = 'kiralik'),
                        ),
                        if (AgMotor.ornek.yetkili('disa_aktar'))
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
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child:
                      liste.isEmpty
                          ? Center(
                            child: AltinDugme(
                              '+ ${L.t('arac.yeni_mulk')}',
                              onTap: () => masaustuAc(context, const MulkFormScreen()),
                            ),
                          )
                          : ValueListenableBuilder<int?>(
                            valueListenable: MasaustuSecim.mulk,
                            builder:
                                (context, id, _) => MulkTablosu(
                                  liste: liste,
                                  esles: esles,
                                  seciliId: id ?? liste.first.id,
                                  simdi: DateTime.now(),
                                  kisa: true,
                                ),
                          ),
                ),
                // Kısa ekranda liste görünsün diye eşleşmeler gizlenir.
                if (firsatlar.isNotEmpty && kisit.maxHeight >= 340) ...[
                  const SizedBox(height: 10),
                  Text(
                    L.t('masaustu.eslesme_firsatlari').toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 1.4,
                      color: MR.altin,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (var i = 0; i < 2 && i < firsatlar.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0x14FFFFFF)),
                            ),
                            child: Row(
                              children: [
                                Avatar(firsatlar[i].$2.ad, boyut: 30, anahtar: firsatlar[i].$2.id),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${firsatlar[i].$2.ad} → ${firsatlar[i].$1.baslik}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      SolukYazi(L.t('masaustu.uyum_yuzde', {'p': firsatlar[i].$3}), boyut: 11.5),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => musteriyeSunum(context, s, firsatlar[i].$1, firsatlar[i].$2),
                                  child: Text(
                                    L.t('masaustu.gonder'),
                                    style: const TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
    );
  }
}

class _OneCikan extends StatelessWidget {
  const _OneCikan({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: MasaustuSecim.mulk,
      builder: (context, id, _) {
        final aktif = s.mulkler.where((m) => !m.kapandi).toList();
        mulkleriSirala(aktif, 'yeni');
        final m = s.mulkById(id) ?? (aktif.isNotEmpty ? aktif.first : null);
        if (m == null) {
          return Panel(child: Bosluk(L.t('masaustu.mulk_yok'), ikon: Icons.home_work_outlined));
        }
        final altin = m.islem == 'satilik' ? Doviz.altinKarsilik(m.fiyat) : null;
        final cevre = CevreAnalizi.sonuc(m);
        final eslesme = s.eslesmelerMulk(m);
        String varYok(bool b) => b ? L.t('widgets.var') : L.t('widgets.yok');
        final ozellik = [
          if (m.m2 > 0) '${m.m2.toStringAsFixed(0)} m²',
          if (m.yapili && m.oda > 0) '${m.oda} ${L.t('masaustu.oda').toLowerCase()}',
          if (m.yapili) '${m.kat}${m.toplamKat == null ? '' : '/${m.toplamKat}'}. ${L.t('masaustu.kat').toLowerCase()}',
          if (m.yapili) L.t('masaustu.yasinda', {'n': m.binaYasi}),
          if (m.yapili) '${L.t('masaustu.asansor')} ${varYok(m.asansor).toLowerCase()}',
        ].join(' · ');
        return Panel(
          vurgu: true,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      m.fotolar.isEmpty
                          ? DecoratedBox(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(colors: [Color(0xFF1B3A6B), Color(0xFF13305E)]),
                            ),
                            child: Icon(Icons.home_work_outlined, color: Colors.white.withValues(alpha: 0.4), size: 40),
                          )
                          : MulkFoto(m.fotolar.first.ad),
                      Positioned(
                        left: 10,
                        top: 10,
                        child: Rozet(
                          m.islem == 'kiralik' ? L.t('portfolio.kiralik') : L.t('portfolio.satilik'),
                          MR.altin,
                          MR.lacivert,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () => MasaustuKabuk.git(context, MS.portfoy),
                child: Text(
                  m.baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        fiyatMetni(m),
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: MR.altin),
                      ),
                    ),
                  ),
                  if (altin != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          altin,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: MR.altin, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (ozellik.isNotEmpty) SolukYazi(ozellik, boyut: 12, renk: MR.ikincil),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AltinDugme(
                      L.t('masaustu.qr_tabela'),
                      yukseklik: 36,
                      onTap: () => MulkIslem.tabela(context, s, m),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: CizgiDugme(
                      L.t('masaustu.sozlesme'),
                      yukseklik: 36,
                      onTap: () => MulkIslem.sozlesme(context, m),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: CizgiDugme(
                      L.t('masaustu.sahip_raporu'),
                      yukseklik: 36,
                      onTap: () => MulkIslem.sahipRaporu(context, s, m),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: CizgiDugme(
                      L.t('masaustu.sunum_pdf'),
                      yukseklik: 36,
                      onTap: () => MulkIslem.sunumPdf(context, s, m),
                    ),
                  ),
                ],
              ),
              if (cevre != null) ...[const SizedBox(height: 10), CevreSayilari(cevre)],
              if (eslesme.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${L.t('masaustu.uyan_musteriler')}: ', style: const TextStyle(color: MR.ikincil)),
                      TextSpan(
                        text: [
                          for (final r in eslesme.take(2))
                            if (s.musteriById(r.talep.musteriId) case final k?) '${k.ad} %${r.score}',
                        ].join(' · '),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                      if (eslesme.length > 2)
                        TextSpan(text: ' · +${eslesme.length - 2}', style: const TextStyle(color: MR.ikincil)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _GununPlani extends StatelessWidget {
  const _GununPlani({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final bugun = Randevu.gunIcin(s.randevular, simdi);
    final yarin = Randevu.gunIcin(s.randevular, simdi.add(const Duration(days: 1)));
    final geri = s.geriBildirimBekleyen(simdi);
    Widget satir(Randevu r) {
      final alt = [
        s.mulkById(r.mulkId)?.baslik,
        s.musteriById(r.musteriId)?.ad,
        if (r.yer.isNotEmpty) r.yer,
      ].whereType<String>().join(' · ');
      final renk = randevuRengi(r.tur);
      return InkWell(
        onTap: () => randevuAc(context, r: r),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 50,
                  child: Text(
                    DateFormat.Hm(L.intlYerel).format(r.baslangic),
                    style: TextStyle(color: renk, fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                ),
                Container(width: 2, color: renk),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.gorunenBaslik,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          decoration: r.yapildi ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (alt.isNotEmpty) SolukYazi(alt, boyut: 11.5),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            L.t('main.bugun'),
            sag: InkWell(
              onTap: () => randevuAc(context, gun: simdi),
              child: const Icon(Icons.add_circle_outline_rounded, color: MR.altin, size: 22),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                if (bugun.isEmpty) SolukYazi(L.t('masaustu.bugun_bos')),
                for (final r in bugun) satir(r),
                if (yarin.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    L.t('masaustu.yarin').toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 1.4,
                      color: MR.etiket,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final r in yarin) satir(r),
                ],
              ],
            ),
          ),
          if (geri.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => geriBildirimSor(context, s, geri.first),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x1AE9B94E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x59E9B94E)),
                ),
                child: Text(
                  L.t('masaustu.geri_bildirim_sor', {'ad': geri.first.gorunenBaslik}),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: MR.altinAcik, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KomisyonGrafigi extends StatelessWidget {
  const _KomisyonGrafigi({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final kom = Komisyon(s);
    final aylar = [for (var i = 11; i >= 0; i--) DateTime(simdi.year, simdi.month - i, 1)];
    final degerler = [
      for (final a in aylar)
        kom.isler
            .where((m) => kom.tarih(m).year == a.year && kom.tarih(m).month == a.month)
            .fold(0.0, (x, m) => x + kom.tutar(m)),
    ];
    final yil = kom.isler.where((m) => kom.tarih(m).year == simdi.year).fold(0.0, (x, m) => x + kom.tutar(m));
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => MasaustuKabuk.git(context, MS.gelir),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelBaslik(
              L.t('masaustu.komisyon_yil', {'y': simdi.year}),
              sag: Text(
                kisaTl(yil),
                style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
            Expanded(child: SutunGrafik(etiketler: [for (final a in aylar) ayKisa(a.month)], alt: degerler)),
          ],
        ),
      ),
    );
  }
}

class _MiniHarita extends StatelessWidget {
  const _MiniHarita({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final konumlu = [
      for (final m in s.mulkler)
        if (!m.kapandi && m.enlem != null && m.boylam != null) m,
    ];
    final duraklar = Rota.duraklar(s, DateTime.now());
    LatLngBounds? sinir;
    if (konumlu.length > 1) {
      sinir = LatLngBounds.fromPoints([for (final m in konumlu) LatLng(m.enlem!, m.boylam!)]);
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('masaustu.portfoy_haritasi'), altBosluk: 8, sag: const SolukYazi('OpenStreetMap')),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child:
                  konumlu.isEmpty
                      ? Container(
                        color: const Color(0xFF0A1A30),
                        alignment: Alignment.center,
                        child: SolukYazi(L.t('masaustu.konumlu_mulk_yok')),
                      )
                      : IgnorePointer(
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: LatLng(konumlu.first.enlem!, konumlu.first.boylam!),
                            initialZoom: 12,
                            initialCameraFit:
                                sinir == null
                                    ? null
                                    : CameraFit.bounds(bounds: sinir, padding: const EdgeInsets.all(36), maxZoom: 15),
                            backgroundColor: const Color(0xFF0A1A30),
                            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                          ),
                          children: [
                            ColorFiltered(
                              colorFilter: const ColorFilter.matrix(<double>[
                                -0.55, -0.25, -0.05, 0, 205, //
                                -0.25, -0.50, -0.05, 0, 210, //
                                -0.20, -0.25, -0.30, 0, 225, //
                                0, 0, 0, 1, 0,
                              ]),
                              child: TileLayer(
                                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName: 'com.compasspro.app',
                              ),
                            ),
                            MarkerLayer(
                              markers: [
                                for (final m in konumlu)
                                  Marker(
                                    point: LatLng(m.enlem!, m.boylam!),
                                    width: 90,
                                    height: 26,
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: m.islem == 'kiralik' ? const Color(0xFF3B82F6) : MR.altin,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          kisaTl(m.fiyat).replaceAll(' ₺', ''),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: m.islem == 'kiralik' ? Colors.white : MR.lacivert,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SolukYazi(
                  duraklar.isEmpty
                      ? L.t('rota.bos')
                      : '${L.t('masaustu.bugunun_rotasi')}: ${duraklar.map((d) => s.mulkById(d.randevu.mulkId)?.ilce ?? d.randevu.gorunenBaslik).join(' → ')}',
                  boyut: 12,
                  renk: MR.ikincil,
                ),
              ),
              InkWell(
                onTap: () => MasaustuKabuk.git(context, MS.harita),
                child: Text(
                  L.t('masaustu.haritada_ac'),
                  style: const TextStyle(color: MR.mavi, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tahsilat extends StatelessWidget {
  const _Tahsilat({required this.s});
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final kom = Komisyon(s);
    final l = kom.alacaklar;
    final toplam = l.fold(0.0, (a, m) => a + kom.kalan(m));
    Widget kisayol(String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
      child: Text(t, style: const TextStyle(fontSize: 11, color: Color(0xFFB9C6DD))),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(
            L.t('masaustu.tahsilat'),
            sag: Text(tl(toplam), style: const TextStyle(color: MR.kirmizi, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          Expanded(
            child:
                l.isEmpty
                    ? SolukYazi(L.t('masaustu.alacak_yok'))
                    : ListView(
                      children: [
                        for (final m in l)
                          InkWell(
                            onTap: () => tahsilatDuzenle(context, s, m),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.baslik,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontSize: 13),
                                        ),
                                        SolukYazi(
                                          m.komisyonVade == null
                                              ? L.t('tahsil.vade_yok')
                                              : '${L.t('masaustu.vade')} ${DateFormat('d MMMM', L.intlYerel).format(m.komisyonVade!)}',
                                          boyut: 11.5,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    tl(kom.kalan(m)),
                                    style: const TextStyle(
                                      color: MR.kirmizi,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              kisayol('Ctrl+N ${L.t('arac.yeni_mulk').toLowerCase()}'),
              kisayol('Ctrl+K ${L.t('masaustu.ara_kisa')}'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lacivert kadranlı, altın çerçeveli analog saat.
class AnalogSaat extends CustomPainter {
  AnalogSaat(this.an);
  final DateTime an;

  @override
  void paint(Canvas c, Size boyut) {
    final r = boyut.shortestSide / 2;
    final m = Offset(boyut.width / 2, boyut.height / 2);
    final cerceve = Rect.fromCircle(center: m, radius: r);
    c.drawCircle(
      m,
      r,
      Paint()
        ..shader = const SweepGradient(
          colors: [Color(0xFFFFE9A8), Color(0xFFB98A2C), Color(0xFFF6D88A), Color(0xFFB98A2C), Color(0xFFFFE9A8)],
        ).createShader(cerceve),
    );
    c.drawCircle(
      m,
      r - 4,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF1B3A6B), Color(0xFF0B1F3A), Color(0xFF06111F)],
          stops: [0, 0.75, 1],
        ).createShader(cerceve),
    );
    for (var i = 0; i < 60; i++) {
      final a = i * 6 * 3.141592653589793 / 180;
      final buyuk = i % 15 == 0, saat = i % 5 == 0;
      final ic = r - (buyuk ? 20 : (saat ? 15 : 9));
      final dis = r - 8;
      final yon = Offset(sin(a), -cos(a));
      c.drawLine(
        m + yon * ic,
        m + yon * dis,
        Paint()
          ..color = saat ? const Color(0xFFE9B94E) : const Color(0x55FFFFFF)
          ..strokeWidth = buyuk ? 3.2 : (saat ? 2 : 1)
          ..strokeCap = StrokeCap.round,
      );
    }
    void ibre(double aci, double boy, double kalinlik, Color renk, {double kuyruk = 0}) {
      final yon = Offset(sin(aci), -cos(aci));
      c.drawLine(
        m - yon * kuyruk,
        m + yon * boy,
        Paint()
          ..color = renk
          ..strokeWidth = kalinlik
          ..strokeCap = StrokeCap.round,
      );
    }

    const pi2 = 2 * 3.141592653589793;
    final sn = an.second + an.millisecond / 1000;
    final dk = an.minute + sn / 60;
    final sa = (an.hour % 12) + dk / 60;
    ibre(sa / 12 * pi2, r * 0.48, 5.5, Colors.white, kuyruk: r * 0.08);
    ibre(dk / 60 * pi2, r * 0.70, 3.5, Colors.white, kuyruk: r * 0.10);
    ibre(an.second / 60 * pi2, r * 0.78, 1.6, const Color(0xFFE9B94E), kuyruk: r * 0.18);
    c.drawCircle(m, 6, Paint()..color = const Color(0xFFE9B94E));
    c.drawCircle(m, 2.5, Paint()..color = const Color(0xFF0B1F3A));
  }

  @override
  bool shouldRepaint(AnalogSaat o) => o.an.second != an.second || o.an.minute != an.minute;
}

/// Kur şeridinin üstünde: yanıp sönen yeşil nokta, son güncelleme saati ve kaynak.
class _CanliBaslik extends StatefulWidget {
  const _CanliBaslik();
  @override
  State<_CanliBaslik> createState() => _CanliBaslikState();
}

class _CanliBaslikState extends State<_CanliBaslik> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Doviz.surum,
      builder: (context, _, _) {
        final z = Doviz.anlikZaman;
        return Row(
          children: [
            FadeTransition(
              opacity: Tween(begin: 0.35, end: 1.0).animate(_a),
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: MR.yesil,
                  boxShadow: [BoxShadow(color: MR.yesil, blurRadius: 6)],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              [
                L.t('masaustu.canli_piyasa').toUpperCase(),
                if (z != null) L.t('masaustu.guncellendi', {'saat': DateFormat.Hm(L.intlYerel).format(z)}),
              ].join(' · '),
              style: const TextStyle(
                color: Color(0xFF6EE7B7),
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                L.t('masaustu.kur_kaynagi'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(color: MR.soluk, fontSize: 11),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Kur şeridinin altında günün özeti: her çip ilgili sayfayı açar.
class _GununOzeti extends StatelessWidget {
  const _GununOzeti({required this.s});
  final AppState s;
  @override
  Widget build(BuildContext context) {
    final simdi = DateTime.now();
    final randevu = s.randevular.where((r) => Randevu.ayniGun(r.baslangic, simdi) && !r.yapildi).length;
    final ara = s.takipEdilecekler(simdi).length;
    final tahsil =
        Komisyon(
          s,
        ).alacaklar.where((m) => m.komisyonVade != null && m.komisyonVade!.difference(simdi).inDays <= 7).length;
    final yetki =
        s.mulkler
            .where((m) => !m.kapandi && m.yetkiBitis != null && m.yetkiBitis!.difference(simdi).inDays <= 30)
            .length;
    Widget cip(IconData ikon, Color renk, String metin, int sayfa) => Material(
      color: Colors.white.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: renk.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => MasaustuKabuk.git(context, sayfa),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 15, color: renk),
              const SizedBox(width: 6),
              Text(metin, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        cip(Icons.event_rounded, MR.mavi, L.t('masaustu.ozet_randevu', {'n': randevu}), MS.ajanda),
        cip(Icons.phone_in_talk_rounded, MR.mor, L.t('masaustu.ozet_ara', {'n': ara}), MS.musteriler),
        if (AgMotor.ornek.yetkili('gelir'))
          cip(Icons.payments_rounded, MR.altin, L.t('masaustu.ozet_tahsil', {'n': tahsil}), MS.gelir),
        cip(Icons.hourglass_bottom_rounded, MR.kirmizi, L.t('masaustu.ozet_yetki', {'n': yetki}), MS.portfoy),
      ],
    );
  }
}
