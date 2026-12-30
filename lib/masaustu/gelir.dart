import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../models.dart';
import '../screens/gelir_screen.dart' show tahminiKomisyon;
import '../screens/kira_screen.dart';
import '../widgets.dart';
import 'ortak.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ortak.dart' show Yetki;
import 'ag/ag_ui.dart';
import 'ag/ofis_ui.dart';

/// Komisyon hesapları (Gelir ve Bugün sayfaları ortak kullanır).
class Komisyon {
  Komisyon(this.s)
    : oran = double.tryParse(s.ayar['gelir_oran'] ?? '') ?? 2,
      kiraAy = double.tryParse(s.ayar['gelir_kira_ay'] ?? '') ?? 1,
      taraf = int.tryParse(s.ayar['gelir_taraf'] ?? '') ?? 1;
  final AppState s;
  final double oran, kiraAy;
  final int taraf;

  List<Mulk> get isler => [
    for (final m in s.mulkler)
      if (m.kapandi && (m.kapanisFiyat ?? 0) > 0) m,
  ]..sort((a, b) => tarih(b).compareTo(tarih(a)));

  DateTime tarih(Mulk m) => m.kapanisTarih ?? m.olusturma;
  double tutar(Mulk m) => m.komisyonAnlasma ?? tahminiKomisyon(m, oran: oran, kiraAy: kiraAy, taraf: taraf);
  double tahsil(Mulk m) => m.komisyonTahsil.clamp(0, tutar(m)).toDouble();
  double kalan(Mulk m) => (tutar(m) - m.komisyonTahsil).clamp(0, double.infinity).toDouble();

  /// Takip edilen alacaklar: anlaşma girilmiş ya da kısmen ödenmiş, kalanı olan işler.
  List<Mulk> get alacaklar => [
    for (final m in isler)
      if (kalan(m) > 0 && (m.komisyonAnlasma != null || m.komisyonTahsil > 0)) m,
  ]..sort((a, b) => (a.komisyonVade ?? DateTime(9999)).compareTo(b.komisyonVade ?? DateTime(9999)));

  /// [yil] yılının 12 ayı için (tahsil, kalan) toplamları.
  (List<double>, List<double>) aylik(int yil) {
    final t = List<double>.filled(12, 0), k = List<double>.filled(12, 0);
    for (final m in isler) {
      final d = tarih(m);
      if (d.year != yil) continue;
      t[d.month - 1] += tahsil(m);
      k[d.month - 1] += kalan(m);
    }
    return (t, k);
  }
}

/// Tahsilat düzenleme penceresi.
Future<void> tahsilatDuzenle(BuildContext context, AppState s, Mulk m) async {
  final kom = Komisyon(s);
  final anlasma = TextEditingController(text: kom.tutar(m).toStringAsFixed(0));
  final tahsil = TextEditingController(text: m.komisyonTahsil > 0 ? m.komisyonTahsil.toStringAsFixed(0) : '');
  DateTime? vade = m.komisyonVade;
  final tamam = await showDialog<bool>(
    context: context,
    builder:
        (ctx) => StatefulBuilder(
          builder:
              (ctx, yenile) => AlertDialog(
                title: Text(m.baslik, maxLines: 2, overflow: TextOverflow.ellipsis),
                content: SizedBox(
                  width: 380,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: anlasma,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: L.t('tahsil.anlasilan'), suffixText: '₺'),
                      ),
                      TextField(
                        controller: tahsil,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: L.t('tahsil.tahsil_edilen'), suffixText: '₺'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_outlined),
                        title: Text(L.t('tahsil.vade')),
                        subtitle: Text(vade == null ? L.t('tahsil.vade_yok') : fmtDate(vade!)),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: vade ?? DateTime.now().add(const Duration(days: 7)),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 3650)),
                          );
                          if (d != null) yenile(() => vade = d);
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
                  ),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L.t('profile.kaydet'))),
                ],
              ),
        ),
  );
  if (tamam != true) return;
  final y =
      Mulk.fromMap(m.toMap())
        ..komisyonAnlasma = parseNum(anlasma.text) ?? kom.tutar(m)
        ..komisyonTahsil = parseNum(tahsil.text) ?? 0
        ..komisyonVade = vade;
  await s.saveMulk(y);
}

/// Masaüstü gelir ve tahsilat sayfası.
class MGelir extends StatefulWidget {
  const MGelir({super.key});
  @override
  State<MGelir> createState() => _MGelirState();
}

class _MGelirState extends State<MGelir> {
  int _yil = DateTime.now().year;

  Future<void> _sayiSor(AppState s, String anahtar, String etiket, double mevcut) async {
    final c = TextEditingController(text: mevcut.toString().replaceAll(RegExp(r'\.0$'), ''));
    final r = await showDialog<double>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(etiket),
            content: TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(L.t('profile.kaydet'))),
            ],
          ),
    );
    if (r != null && r >= 0) await s.setAyar(anahtar, '$r');
  }

  Future<void> _tahsilatEkle(AppState s, Komisyon kom) async {
    final l = kom.isler;
    if (l.isEmpty) {
      snack(context, L.t('gelir.bos'));
      return;
    }
    final m = await showDialog<Mulk>(
      context: context,
      builder:
          (ctx) => SimpleDialog(
            title: Text(L.t('masaustu.is_sec')),
            children: [
              SizedBox(
                width: 420,
                height: 420,
                child: ListView(
                  children: [
                    for (final m in l)
                      ListTile(
                        title: Text(m.baslik),
                        subtitle: Text('${tarihKisa(kom.tarih(m))} · ${tl(kom.tutar(m))}'),
                        onTap: () => Navigator.pop(ctx, m),
                      ),
                  ],
                ),
              ),
            ],
          ),
    );
    if (m != null && mounted) await tahsilatDuzenle(context, s, m);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final kom = Komisyon(s);
    final simdi = DateTime.now();
    final isler = kom.isler;
    final yilIsler = isler.where((m) => kom.tarih(m).year == _yil).toList();
    final gecenYil = isler.where((m) => kom.tarih(m).year == _yil - 1);
    final buAy = isler.where((m) => kom.tarih(m).year == simdi.year && kom.tarih(m).month == simdi.month);
    double topla(Iterable<Mulk> l) => l.fold(0.0, (a, m) => a + kom.tutar(m));
    final yilToplam = topla(yilIsler);
    final gecenToplam = topla(gecenYil);
    final tahsilToplam = isler.fold(0.0, (a, m) => a + kom.tahsil(m));
    final genel = topla(isler);
    final alacaklar = kom.alacaklar;
    final alacakToplam = alacaklar.fold(0.0, (a, m) => a + kom.kalan(m));
    final yakin =
        alacaklar.where((m) => m.komisyonVade != null && m.komisyonVade!.difference(simdi).inDays <= 7).length;
    final (tAy, kAy) = kom.aylik(_yil);
    final yillar = {simdi.year, simdi.year - 1, for (final m in isler) kom.tarih(m).year}.toList()..sort();

    Widget kpi(String baslik, String deger, String alt, Color renk, {Color? altRenk}) => Expanded(
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SolukYazi(baslik, boyut: 13, renk: MR.ikincil),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(deger, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: renk)),
            ),
            SolukYazi(alt, boyut: 12, renk: altRenk ?? renk, kalin: true),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(
          L.t('masaustu.gelir_tahsilat'),
          alt: L.t('masaustu.gelir_alt'),
          sag: [
            for (final y in yillar.reversed.take(3))
              Cip('$y', secili: y == _yil, onTap: () => setState(() => _yil = y)),
            if (AgMotor.ornek.yetkili('kira'))
              CizgiDugme(L.t('kira.baslik'), onTap: () => masaustuAc(context, const KiraScreen())),
            AltinDugme('+ ${L.t('masaustu.tahsilat_ekle')}', onTap: () => _tahsilatEkle(s, kom)),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 116,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              kpi(
                L.t('gelir.bu_ay'),
                tl(topla(buAy)),
                L.t('gelir.islem_n', {'n': buAy.length}),
                Colors.white,
                altRenk: MR.altin,
              ),
              const SizedBox(width: 12),
              kpi(
                L.t('masaustu.yil_n', {'y': _yil}),
                tl(yilToplam),
                [
                  L.t('gelir.islem_n', {'n': yilIsler.length}),
                  if (gecenToplam > 0)
                    L.t('masaustu.gecen_yil', {
                      'p': '${yilToplam >= gecenToplam ? '+' : ''}%${L.sayi((yilToplam / gecenToplam - 1) * 100, 0)}',
                    }),
                ].join(' · '),
                MR.yesil,
              ),
              const SizedBox(width: 12),
              kpi(
                L.t('tahsil.tahsil_edilen'),
                tl(tahsilToplam),
                genel <= 0 ? '' : '%${L.sayi(tahsilToplam / genel * 100, 0)}',
                MR.yesil,
              ),
              const SizedBox(width: 12),
              kpi(
                L.t('tahsil.alacak'),
                tl(alacakToplam),
                [
                  L.t('gelir.islem_n', {'n': alacaklar.length}),
                  if (yakin > 0) L.t('masaustu.vadesi_yakin', {'n': yakin}),
                ].join(' · '),
                MR.kirmizi,
              ),
              const SizedBox(width: 12),
              kpi(
                L.t('masaustu.ortalama_komisyon'),
                tl(yilIsler.isEmpty ? 0 : yilToplam / yilIsler.length),
                L.t('masaustu.islem_basina'),
                const Color(0xFF93C5FD),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          flex: 11,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 13,
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PanelBaslik(
                        L.t('masaustu.aylik_komisyon', {'y': _yil}),
                        sag: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 9, height: 9, color: MR.altin),
                            const SizedBox(width: 4),
                            SolukYazi(L.t('tahsil.tahsil_edilen'), boyut: 11.5),
                            const SizedBox(width: 10),
                            Container(width: 9, height: 9, color: const Color(0xFFF87171)),
                            const SizedBox(width: 4),
                            SolukYazi(L.t('tahsil.alacak'), boyut: 11.5),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SutunGrafik(
                          etiketler: [for (var i = 1; i <= 12; i++) ayKisa(i)],
                          alt: tAy,
                          ust: kAy,
                          vurguSon: _yil == simdi.year,
                          degerYaz: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 8,
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PanelBaslik(L.t('tahsil.alacaklar'), sag: SolukYazi(L.t('masaustu.vadeye_gore'))),
                      Expanded(
                        child:
                            alacaklar.isEmpty
                                ? Bosluk(L.t('masaustu.alacak_yok'), ikon: Icons.verified_outlined)
                                : ListView(
                                  children: [for (final m in alacaklar) _AlacakKarti(m: m, kom: kom, simdi: simdi)],
                                ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _sayiSor(s, 'gelir_oran', L.t('gelir.oran'), kom.oran),
                              child: BilgiKutu(
                                L.t('masaustu.satis_orani'),
                                '%${L.sayi(kom.oran, kom.oran % 1 == 0 ? 0 : 1)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              onTap: () => _sayiSor(s, 'gelir_kira_ay', L.t('gelir.kira_ay'), kom.kiraAy),
                              child: BilgiKutu(
                                L.t('masaustu.kirada'),
                                L.t('masaustu.n_aylik', {'n': L.sayi(kom.kiraAy, kom.kiraAy % 1 == 0 ? 0 : 1)}),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              onTap: () => s.setAyar('gelir_taraf', kom.taraf == 2 ? '1' : '2'),
                              child: BilgiKutu(
                                L.t('masaustu.taraf'),
                                kom.taraf == 2 ? L.t('gelir.iki_taraf') : L.t('gelir.tek_taraf'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          flex: 10,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 13, child: _SonIsler(isler: isler, kom: kom)),
              const SizedBox(width: 14),
              Expanded(
                flex: 8,
                child:
                    context.watch<AgMotor>().ofis && AgMotor.ornek.yonetici
                        ? const _EkipVeKaynak()
                        : const _Kaynaklar(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlacakKarti extends StatelessWidget {
  const _AlacakKarti({required this.m, required this.kom, required this.simdi});
  final Mulk m;
  final Komisyon kom;
  final DateTime simdi;

  @override
  Widget build(BuildContext context) {
    final t = kom.tutar(m);
    final oran = t <= 0 ? 0.0 : (m.komisyonTahsil / t).clamp(0.0, 1.0);
    final gun = m.komisyonVade?.difference(simdi).inDays;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => tahsilatDuzenle(context, kom.s, m),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        m.baslik,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 14.5),
                      ),
                    ),
                    Text(
                      tl(kom.kalan(m)),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: gun != null && gun <= 7 ? MR.kirmizi : MR.altinAcik,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: oran,
                    minHeight: 5,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                    color: MR.altin,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SolukYazi(
                        m.komisyonVade == null
                            ? L.t('tahsil.vade_yok')
                            : '${L.t('masaustu.vade')} ${fmtDate(m.komisyonVade!)}${gun == null ? '' : ' · ${L.t('masaustu.n_gun', {'n': gun})}'}',
                        boyut: 11.5,
                      ),
                    ),
                    SolukYazi(L.t('masaustu.yuzde_tahsil', {'p': L.sayi(oran * 100, 0)}), boyut: 11.5),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SonIsler extends StatelessWidget {
  const _SonIsler({required this.isler, required this.kom});
  final List<Mulk> isler;
  final Komisyon kom;

  @override
  Widget build(BuildContext context) {
    const bs = TextStyle(fontSize: 11.5, color: MR.soluk, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    Widget h(String t, int f, {TextAlign hiza = TextAlign.left, TextStyle? stil}) => Expanded(
      flex: f,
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
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('gelir.son_isler'), sag: SolukYazi(L.t('masaustu.satira_tikla_tahsilat'))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                h(L.t('masaustu.islem').toUpperCase(), 5, stil: bs),
                h(L.t('masaustu.tur').toUpperCase(), 2, stil: bs),
                h(L.t('masaustu.kapanis').toUpperCase(), 3, stil: bs),
                h(L.t('masaustu.bedel').toUpperCase(), 4, hiza: TextAlign.right, stil: bs),
                h(L.t('masaustu.komisyon').toUpperCase(), 3, hiza: TextAlign.right, stil: bs),
                h(L.t('masaustu.tahsil').toUpperCase(), 3, hiza: TextAlign.right, stil: bs),
                h(L.t('masaustu.durum').toUpperCase(), 2, stil: bs),
              ],
            ),
          ),
          const Divider(height: 1, color: MR.cizgi),
          Expanded(
            child:
                isler.isEmpty
                    ? Bosluk(L.t('gelir.bos'))
                    : ListView(
                      children: [
                        for (final m in isler)
                          InkWell(
                            onTap: () => tahsilatDuzenle(context, kom.s, m),
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: MR.cizgi))),
                              child: Row(
                                children: [
                                  h(
                                    m.baslik,
                                    5,
                                    stil: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  h(m.durum == 'kiralandi' ? L.t('masaustu.kira') : L.t('masaustu.satis'), 2),
                                  h(tarihKisa(kom.tarih(m)), 3),
                                  h(
                                    '${tl(m.kapanisFiyat ?? 0)}${m.durum == 'kiralandi' ? L.t('ortak.her_ay') : ''}',
                                    4,
                                    hiza: TextAlign.right,
                                  ),
                                  h(
                                    tl(kom.tutar(m)),
                                    3,
                                    hiza: TextAlign.right,
                                    stil: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: MR.altinAcik,
                                    ),
                                  ),
                                  h(tl(m.komisyonTahsil), 3, hiza: TextAlign.right),
                                  Expanded(
                                    flex: 2,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child:
                                          kom.kalan(m) <= 0
                                              ? Rozet(
                                                L.t('masaustu.tamam'),
                                                const Color(0x2E34D399),
                                                const Color(0xFF6EE7B7),
                                              )
                                              : m.komisyonTahsil > 0
                                              ? Rozet(
                                                L.t('masaustu.kismi'),
                                                const Color(0x2EFACC15),
                                                const Color(0xFFFDE68A),
                                              )
                                              : Rozet(
                                                L.t('masaustu.bekliyor'),
                                                const Color(0x2EFB7185),
                                                const Color(0xFFFDA4AF),
                                              ),
                                    ),
                                  ),
                                  if (AgMotor.ornek.ofis && AgMotor.ornek.yetkili(Yetki.komisyon))
                                    IconButton(
                                      tooltip: L.t('prim.baslik'),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => primPenceresi(context, kom, m),
                                      icon: Icon(
                                        Icons.pie_chart_outline_rounded,
                                        size: 18,
                                        color: AgMotor.ornek.primler.containsKey(m.id) || AgMotor.ornek.komisyonlar.containsKey(m.id)
                                            ? MR.altin
                                            : MR.soluk,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
          ),
        ],
      ),
    );
  }
}

class _Kaynaklar extends StatelessWidget {
  const _Kaynaklar();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final say = <String, int>{};
    for (final k in s.musteriler) {
      final ad = k.kaynak.trim().isEmpty ? L.t('masaustu.diger') : k.kaynak.trim();
      say[ad] = (say[ad] ?? 0) + 1;
    }
    final l = say.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final toplam = s.musteriler.length;
    const renkler = [MR.altin, MR.mavi, Color(0xFFF472B6), MR.yesil, Color(0xFFA78BFA), Color(0xFF94A3B8)];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('masaustu.musteri_kaynaklari'), sag: SolukYazi(L.t('masaustu.n_musteri', {'n': toplam}))),
          Expanded(
            child:
                l.isEmpty
                    ? Bosluk(L.t('masaustu.musteri_yok'))
                    : ListView(
                      children: [
                        for (var i = 0; i < l.length && i < 8; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    l[i].key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: MR.ikincil, fontSize: 13),
                                  ),
                                ),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(5),
                                    child: LinearProgressIndicator(
                                      value: l[i].value / toplam,
                                      minHeight: 9,
                                      backgroundColor: Colors.white.withValues(alpha: 0.07),
                                      color: renkler[i % renkler.length],
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 48,
                                  child: Text(
                                    '%${L.sayi(l[i].value / toplam * 100, 0)}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
          ),
        ],
      ),
    );
  }
}

/// Yönetici, ofis ağında: danışman performansı ile müşteri kaynakları arasında geçiş.
class _EkipVeKaynak extends StatefulWidget {
  const _EkipVeKaynak();
  @override
  State<_EkipVeKaynak> createState() => _EkipVeKaynakState();
}

class _EkipVeKaynakState extends State<_EkipVeKaynak> {
  bool _ekip = true;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Cip(L.t('ag.ekip_performansi'), secili: _ekip, onTap: () => setState(() => _ekip = true)),
            const SizedBox(width: 6),
            Cip(L.t('masaustu.musteri_kaynaklari'), secili: !_ekip, onTap: () => setState(() => _ekip = false)),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(child: _ekip ? const _Ekip() : const _Kaynaklar()),
      ],
    );
  }
}

class _Ekip extends StatelessWidget {
  const _Ekip();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ag = context.watch<AgMotor>();
    final kom = Komisyon(s);
    final yil = DateTime.now().year;
    final ay = DateTime.now();
    String kimin(String tablo, int? id) => ag.sorumlu(tablo, id) ?? ag.olusturan(tablo, id) ?? ag.ben;
    final kisiler = {ag.ben: ag.benAd, ...ag.adlar};
    final satirlar = [
      for (final e in kisiler.entries)
        (
          k: e.key,
          ad: e.value.isEmpty ? e.key : e.value,
          portfoy: s.mulkler.where((m) => !m.kapandi && kimin('mulk', m.id) == e.key).length,
          satis:
              kom.isler.where((m) {
                return kom.tarih(m).year == yil && ag.satisYapan(m).contains(e.key);
              }).length,
          tahsil: kom.isler
              .where((m) => kom.tarih(m).year == yil && kimin('mulk', m.id) == e.key)
              .fold(0.0, (a, m) => a + kom.tahsil(m)),
          hakedis: kom.isler.where((m) => kom.tarih(m).year == yil).fold(0.0, (a, m) {
            // Hakediş, ofis bedeli tahsil ettikçe doğar.
            final tutar = kom.tutar(m);
            return tutar <= 0 ? a : a + ag.primi(e.key, m, tutar) * kom.tahsil(m) / tutar;
          }),
          gosterim:
              s.randevular
                  .where(
                    (r) =>
                        r.baslangic.year == ay.year &&
                        r.baslangic.month == ay.month &&
                        (ag.olusturan('randevu', r.id) ?? ag.ben) == e.key,
                  )
                  .length,
        ),
    ]..sort((a, b) => b.tahsil.compareTo(a.tahsil));
    final enCok = satirlar.fold(0.0, (a, r) => r.tahsil > a ? r.tahsil : a);
    const bs = TextStyle(fontSize: 11, letterSpacing: 1, color: MR.etiket, fontWeight: FontWeight.w800);
    Widget h(String t, int f, {TextStyle? stil, TextAlign hiza = TextAlign.right}) => Expanded(
      flex: f,
      child: Text(
        t,
        textAlign: hiza,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: stil ?? const TextStyle(color: MR.ikincil, fontSize: 13),
      ),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('ag.ekip_performansi'), sag: SolukYazi('$yil')),
          Row(
            children: [
              h(L.t('ag.danisman').toUpperCase(), 5, stil: bs, hiza: TextAlign.left),
              h(L.t('main.portfoy').toUpperCase(), 2, stil: bs),
              h(L.t('ag.satis').toUpperCase(), 2, stil: bs),
              h(L.t('ag.gosterim_ay').toUpperCase(), 3, stil: bs),
              h(L.t('masaustu.tahsil').toUpperCase(), 3, stil: bs),
              h(L.t('ofis.hakedis').toUpperCase(), 3, stil: bs),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: [
                for (final r in satirlar)
                  InkWell(
                    onTap: ag.yonetici ? () => hedefPenceresi(context, r.k) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Row(
                                  children: [
                                    Avatar(r.ad, boyut: 26, anahtar: r.k),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        r.ad,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              h('${r.portfoy}', 2),
                              h('${r.satis}', 2),
                              h('${r.gosterim}', 3),
                              h(
                                kisaTl(r.tahsil),
                                3,
                                stil: const TextStyle(color: MR.altinAcik, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                              h(
                                kisaTl(r.hakedis),
                                3,
                                stil: const TextStyle(
                                  color: Color(0xFF6EE7B7),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          HedefSatiri(kullanici: r.k),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: enCok <= 0 ? 0 : r.tahsil / enCok,
                              minHeight: 5,
                              backgroundColor: Colors.white.withValues(alpha: 0.06),
                              color: kisiRengi(r.k),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
