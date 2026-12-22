import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../kesif.dart';
import '../l10n.dart';
import '../models.dart';
import '../rota.dart';
import '../screens/plan_screen.dart' show RandevuFormu;
import '../widgets.dart';
import 'ortak.dart';
import 'ag/ag_motor.dart';
import 'ag/ag_ui.dart';

DateTime _gunBasi(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _haftaBasi(DateTime d) => _gunBasi(d).subtract(Duration(days: d.weekday - 1));

/// Randevu kutusunun rengi (türüne göre, koyu zeminde okunur).
Color randevuRengi(String tur) => switch (tur) {
  'tapu' => const Color(0xFFE11D48),
  'cekim' => const Color(0xFFD4A017),
  'gorusme' => const Color(0xFF3B82F6),
  'arama' => const Color(0xFF64748B),
  'gosterim' => const Color(0xFF2F7BEA),
  _ => const Color(0xFF94A3B8),
};

Future<void> randevuAc(BuildContext context, {Randevu? r, DateTime? gun}) =>
    pencereAc(context, RandevuFormu(mevcut: r, gun: gun ?? r?.baslangic ?? DateTime.now()));

/// Masaüstü ajanda: gün, hafta ve ay görünümü; randevular sürüklenip taşınır.
class MAjanda extends StatefulWidget {
  const MAjanda({super.key});
  @override
  State<MAjanda> createState() => _MAjandaState();
}

class _MAjandaState extends State<MAjanda> {
  int _gorunum = 1; // 0 gün, 1 hafta, 2 ay
  String _kisi = ''; // ofis ağında: '' herkes, yoksa kullanıcı
  DateTime _odak = _gunBasi(DateTime.now());

  void _kaydir(int yon) => setState(() {
    _odak = switch (_gorunum) {
      0 => _odak.add(Duration(days: yon)),
      1 => _odak.add(Duration(days: 7 * yon)),
      _ => DateTime(_odak.year, _odak.month + yon, 1),
    };
  });

  String _aralik() {
    final f = DateFormat('d MMMM y', L.intlYerel);
    switch (_gorunum) {
      case 0:
        return DateFormat('d MMMM y, EEEE', L.intlYerel).format(_odak);
      case 1:
        final a = _haftaBasi(_odak), b = a.add(const Duration(days: 6));
        return a.month == b.month
            ? '${a.day} – ${f.format(b)}'
            : '${DateFormat('d MMM', L.intlYerel).format(a)} – ${DateFormat('d MMM y', L.intlYerel).format(b)}';
      default:
        return DateFormat('MMMM y', L.intlYerel).format(_odak);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ag = context.watch<AgMotor>();
    final kisiler = {ag.ben: ag.benAd, ...ag.adlar};
    final randevular =
        !ag.ofis || _kisi.isEmpty
            ? s.randevular
            : [
              for (final r in s.randevular)
                if ((ag.olusturan('randevu', r.id) ?? ag.ben) == _kisi) r,
            ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SayfaBasligi(
          L.t('main.ajanda'),
          alt: L.t('masaustu.ajanda_alt'),
          orta: [
            if (ag.ofis) ...[
              Cip(L.t('ag.herkes'), secili: _kisi.isEmpty, onTap: () => setState(() => _kisi = '')),
              for (final e in kisiler.entries)
                Cip(
                  e.key == ag.ben ? L.t('ag.ben') : (e.value.isEmpty ? e.key : e.value),
                  renk: kisiRengi(e.key),
                  secili: _kisi == e.key,
                  onTap: () => setState(() => _kisi = e.key),
                ),
            ],
          ],
          sag: [
            Bolmeli(
              secenekler: [L.t('masaustu.gun'), L.t('masaustu.hafta'), L.t('masaustu.ay')],
              secili: _gorunum,
              onSec: (i) => setState(() => _gorunum = i),
            ),
            AltinDugme('+ ${L.t('masaustu.randevu')}', onTap: () => randevuAc(context, gun: _odak)),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            _aralik(),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          _Ok(Icons.chevron_left_rounded, () => _kaydir(-1)),
                          const SizedBox(width: 6),
                          _Ok(Icons.chevron_right_rounded, () => _kaydir(1)),
                          const SizedBox(width: 8),
                          Cip(L.t('main.bugun'), onTap: () => setState(() => _odak = _gunBasi(DateTime.now()))),
                          const Spacer(),
                          Flexible(
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              alignment: WrapAlignment.end,
                              children: [
                                for (final t in RandevuTuru.liste)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: randevuRengi(t.kod),
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(t.ad, style: const TextStyle(fontSize: 12, color: MR.ikincil)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child:
                            _gorunum == 2
                                ? _AyIzgara(
                                  ay: _odak,
                                  randevular: randevular,
                                  onGun:
                                      (g) => setState(() {
                                        _odak = g;
                                        _gorunum = 0;
                                      }),
                                )
                                : _HaftaIzgara(
                                  gunler:
                                      _gorunum == 0
                                          ? [_odak]
                                          : [for (var i = 0; i < 7; i++) _haftaBasi(_odak).add(Duration(days: i))],
                                  randevular: randevular,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 330,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MiniTakvim(secili: _odak, randevular: s.randevular, onSec: (g) => setState(() => _odak = g)),
                    const SizedBox(height: 14),
                    const _BugununRotasi(),
                    const SizedBox(height: 14),
                    const Expanded(child: _Hatirlaticilar()),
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

class _Ok extends StatelessWidget {
  const _Ok(this.ikon, this.onTap);
  final IconData ikon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.07),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(4), child: Icon(ikon, color: Colors.white, size: 20)),
    ),
  );
}

class _HaftaIzgara extends StatefulWidget {
  const _HaftaIzgara({required this.gunler, required this.randevular});
  final List<DateTime> gunler;
  final List<Randevu> randevular;
  @override
  State<_HaftaIzgara> createState() => _HaftaIzgaraState();
}

class _HaftaIzgaraState extends State<_HaftaIzgara> {
  final _kolonlar = <DateTime, GlobalKey>{};

  GlobalKey _anahtar(DateTime g) => _kolonlar.putIfAbsent(g, GlobalKey.new);

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final simdi = DateTime.now();
    final gorunen = [
      for (final r in widget.randevular)
        if (widget.gunler.any((g) => Randevu.ayniGun(g, r.baslangic))) r,
    ];
    var ilk = 8, son = 20;
    for (final r in gorunen) {
      ilk = math.min(ilk, r.baslangic.hour);
      son = math.max(son, math.min(24, r.bitis.hour + (r.bitis.minute > 0 ? 1 : 0)));
    }
    const sol = 52.0, ust = 46.0;
    return LayoutBuilder(
      builder: (context, k) {
        final saatH = math.max((k.maxHeight - ust - 18) / (son - ilk), 34.0);
        final toplamH = saatH * (son - ilk);
        Widget kolon(DateTime g) {
          final bugun = Randevu.ayniGun(g, simdi);
          final gunun = Randevu.gunIcin(widget.randevular, g);
          // Çakışan randevular yan yana dizilir.
          final sutun = <Randevu, int>{};
          final sutunSonu = <DateTime>[];
          for (final r in gunun) {
            var i = sutunSonu.indexWhere((b) => !b.isAfter(r.baslangic));
            if (i < 0) {
              sutunSonu.add(r.bitis);
              i = sutunSonu.length - 1;
            } else {
              sutunSonu[i] = r.bitis;
            }
            sutun[r] = i;
          }
          final sutunSayisi = math.max(sutunSonu.length, 1);
          return Expanded(
            child: DragTarget<Randevu>(
              onAcceptWithDetails: (d) {
                final kutu = _anahtar(g).currentContext?.findRenderObject() as RenderBox?;
                if (kutu == null) return;
                final y = kutu.globalToLocal(d.offset).dy;
                var dk = (ilk * 60 + y / saatH * 60).round();
                dk = ((dk / 15).round() * 15).clamp(0, 24 * 60 - 15);
                final r = d.data;
                r.baslangic = DateTime(g.year, g.month, g.day, dk ~/ 60, dk % 60);
                s.saveRandevu(r);
              },
              builder:
                  (context, aday, _) => GestureDetector(
                    onDoubleTap: () => randevuAc(context, gun: g),
                    child: Container(
                      key: _anahtar(g),
                      height: toplamH,
                      decoration: BoxDecoration(
                        color:
                            aday.isNotEmpty
                                ? const Color(0x1AE9B94E)
                                : (bugun ? Colors.white.withValues(alpha: 0.035) : Colors.transparent),
                        border: const Border(left: BorderSide(color: MR.cizgi)),
                      ),
                      child: LayoutBuilder(
                        builder: (context, kk) {
                          final w = kk.maxWidth;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final r in gunun)
                                Positioned(
                                  top: (r.baslangic.hour * 60 + r.baslangic.minute - ilk * 60) / 60 * saatH,
                                  left: 4 + (w - 8) / sutunSayisi * sutun[r]!,
                                  width: (w - 8) / sutunSayisi - 3,
                                  height: math.max(r.sureDk / 60 * saatH - 3, 24),
                                  child: _RandevuKutusu(r: r),
                                ),
                              if (bugun && simdi.hour >= ilk && simdi.hour < son)
                                Positioned(
                                  top: (simdi.hour * 60 + simdi.minute - ilk * 60) / 60 * saatH,
                                  left: 0,
                                  right: 0,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFB7185),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      Expanded(child: Container(height: 2, color: const Color(0xFFFB7185))),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
            ),
          );
        }

        return Column(
          children: [
            SizedBox(
              height: ust,
              child: Row(
                children: [
                  const SizedBox(width: sol),
                  for (final g in widget.gunler)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          gradient: Randevu.ayniGun(g, simdi) ? MR.altinGradyan : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              DateFormat('EEE', L.intlYerel).format(g),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Randevu.ayniGun(g, simdi) ? MR.lacivert : MR.soluk,
                              ),
                            ),
                            Text(
                              '${g.day}',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Randevu.ayniGun(g, simdi) ? MR.lacivert : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Container(
                  height: toplamH + 18,
                  padding: const EdgeInsets.only(top: 9, bottom: 9),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var h = ilk; h <= son; h++)
                        Positioned(
                          top: (h - ilk) * saatH,
                          left: 0,
                          right: 0,
                          child: Row(
                            children: [
                              SizedBox(
                                width: sol,
                                child: Transform.translate(
                                  offset: const Offset(0, -7),
                                  child: Text(
                                    '${h.toString().padLeft(2, '0')}:00',
                                    style: const TextStyle(fontSize: 11, color: MR.soluk),
                                  ),
                                ),
                              ),
                              Expanded(child: Container(height: 1, color: MR.cizgi)),
                            ],
                          ),
                        ),
                      Positioned.fill(
                        left: sol,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [for (final g in widget.gunler) kolon(g)],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RandevuKutusu extends StatelessWidget {
  const _RandevuKutusu({required this.r});
  final Randevu r;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final renk = randevuRengi(r.tur);
    final alt = [
      s.mulkById(r.mulkId)?.baslik,
      s.musteriById(r.musteriId)?.ad,
      if (r.yer.isNotEmpty) r.yer,
    ].whereType<String>().join(' · ');
    final kutu = Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 6, 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(renk.withValues(alpha: r.yapildi ? 0.12 : 0.28), const Color(0xFF0B1C36)),
        borderRadius: BorderRadius.circular(8),
        // Ofis ağında sol çizgi randevuyu ekleyen kişinin rengidir.
        border: Border(
          left: BorderSide(
            color: AgMotor.ornek.ofis ? kisiRengi(AgMotor.ornek.olusturan('randevu', r.id) ?? AgMotor.ornek.ben) : renk,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${DateFormat.Hm(L.intlYerel).format(r.baslangic)} ${r.gorunenBaslik}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              decoration: r.yapildi ? TextDecoration.lineThrough : null,
            ),
          ),
          if (alt.isNotEmpty)
            Flexible(
              child: Text(
                alt,
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
                style: const TextStyle(fontSize: 11, color: Color(0xFFD6DEEC)),
              ),
            ),
        ],
      ),
    );
    return Draggable<Randevu>(
      data: r,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 150, height: 44, child: Opacity(opacity: 0.9, child: kutu)),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: kutu),
      child: Tooltip(
        message: L.t('masaustu.cift_tikla_duzenle'),
        waitDuration: const Duration(milliseconds: 700),
        child: GestureDetector(onDoubleTap: () => randevuAc(context, r: r), child: kutu),
      ),
    );
  }
}

class _AyIzgara extends StatelessWidget {
  const _AyIzgara({required this.ay, required this.randevular, required this.onGun});
  final DateTime ay;
  final List<Randevu> randevular;
  final ValueChanged<DateTime> onGun;

  @override
  Widget build(BuildContext context) {
    final ilk = DateTime(ay.year, ay.month, 1);
    final bas = _haftaBasi(ilk);
    final simdi = DateTime.now();
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    DateFormat('EEE', L.intlYerel).format(bas.add(Duration(days: i))),
                    style: const TextStyle(color: MR.soluk, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Column(
            children: [
              for (var h = 0; h < 6; h++)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var d = 0; d < 7; d++)
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final g = bas.add(Duration(days: h * 7 + d));
                              final l = Randevu.gunIcin(randevular, g);
                              final buAy = g.month == ay.month;
                              final bugun = Randevu.ayniGun(g, simdi);
                              return InkWell(
                                onTap: () => onGun(g),
                                child: Container(
                                  margin: const EdgeInsets.all(2),
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: buAy ? 0.04 : 0.01),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: bugun ? MR.altin : Colors.transparent),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${g.day}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: bugun ? MR.altin : (buAy ? Colors.white : MR.etiket),
                                        ),
                                      ),
                                      for (final r in l.take(3))
                                        Text(
                                          '${DateFormat.Hm(L.intlYerel).format(r.baslangic)} ${r.gorunenBaslik}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: randevuRengi(r.tur).withValues(alpha: 1),
                                          ),
                                        ),
                                      if (l.length > 3)
                                        Text('+${l.length - 3}', style: const TextStyle(fontSize: 11, color: MR.soluk)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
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

class _MiniTakvim extends StatelessWidget {
  const _MiniTakvim({required this.secili, required this.randevular, required this.onSec});
  final DateTime secili;
  final List<Randevu> randevular;
  final ValueChanged<DateTime> onSec;

  @override
  Widget build(BuildContext context) {
    final ilk = DateTime(secili.year, secili.month, 1);
    final bas = _haftaBasi(ilk);
    final gunSayisi = DateTime(secili.year, secili.month + 1, 0).day;
    final satir = ((ilk.weekday - 1 + gunSayisi) / 7).ceil();
    final ayinkiler = randevular.where((r) => r.baslangic.year == secili.year && r.baslangic.month == secili.month);
    final simdi = DateTime.now();
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          PanelBaslik(
            DateFormat('MMMM y', L.intlYerel).format(secili),
            altBosluk: 8,
            sag: SolukYazi(L.t('masaustu.n_randevu', {'n': ayinkiler.length})),
          ),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      DateFormat('EEEEE', L.intlYerel).format(bas.add(Duration(days: i))),
                      style: const TextStyle(color: MR.soluk, fontSize: 11),
                    ),
                  ),
                ),
            ],
          ),
          for (var h = 0; h < satir; h++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final g = bas.add(Duration(days: h * 7 + d));
                        if (g.month != secili.month) return const SizedBox(height: 34);
                        final sec = Randevu.ayniGun(g, secili);
                        final var_ = ayinkiler.any((r) => Randevu.ayniGun(r.baslangic, g));
                        final bugun = Randevu.ayniGun(g, simdi);
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => onSec(g),
                          child: Container(
                            height: 34,
                            margin: const EdgeInsets.all(1),
                            decoration: BoxDecoration(
                              gradient: sec ? MR.altinGradyan : null,
                              borderRadius: BorderRadius.circular(8),
                              border: bugun && !sec ? Border.all(color: MR.altin) : null,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${g.day}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: sec ? FontWeight.w800 : FontWeight.w600,
                                    color: sec ? MR.lacivert : MR.ikincil,
                                  ),
                                ),
                                Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: var_ ? (sec ? MR.lacivert : MR.mavi) : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BugununRotasi extends StatelessWidget {
  const _BugununRotasi();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final d = Rota.duraklar(s, DateTime.now());
    const renkler = [Color(0xFF2F7BEA), Color(0xFFE11D48), Color(0xFFD4A017), Color(0xFF16A34A), Color(0xFF7C3AED)];
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('masaustu.bugunun_rotasi'), altBosluk: 10),
          if (d.isEmpty)
            SolukYazi(L.t('rota.bos'))
          else
            for (var i = 0; i < d.length && i < 5; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 11,
                      backgroundColor: renkler[i % renkler.length],
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${DateFormat.Hm(L.intlYerel).format(d[i].randevu.baslangic)} ${d[i].randevu.gorunenBaslik}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          if (d[i].adres.isNotEmpty) SolukYazi(d[i].adres, boyut: 11.5),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          if (d.isNotEmpty) ...[
            const SizedBox(height: 4),
            AltinDugme(
              L.t('masaustu.rotayi_ac'),
              onTap: () {
                kesifIsaretle(s, 'rota');
                openUri(context, Rota.haritaAdresi(d));
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Hatirlaticilar extends StatelessWidget {
  const _Hatirlaticilar();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final simdi = DateTime.now();
    final satirlar = <(DateTime, String, bool)>[
      for (final h in s.hatirlaticilar)
        if (!h.yapildi) (h.zaman, h.metin, h.zaman.isBefore(simdi)),
      for (final m in s.mulkler)
        if (!m.kapandi && m.yetkiBitis != null && m.yetkiBitis!.difference(simdi).inDays <= 30)
          (m.yetkiBitis!, L.t('masaustu.yetki_bitiyor', {'ad': m.baslik}), true),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelBaslik(L.t('masaustu.hatirlaticilar'), altBosluk: 10),
          Expanded(
            child:
                satirlar.isEmpty
                    ? SolukYazi(L.t('masaustu.hatirlatici_yok'))
                    : ListView(
                      children: [
                        for (final r in satirlar)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    r.$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: MR.ikincil, fontSize: 13),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  DateFormat('d MMM', L.intlYerel).format(r.$1),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: r.$3 ? MR.kirmizi : MR.ikincil,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
          ),
          SolukYazi(L.t('masaustu.bildirim_notu', {'dk': s.hatirlatmaDk}), boyut: 11.5),
        ],
      ),
    );
  }
}
