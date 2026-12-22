import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../models.dart';
import '../screens/customers_screen.dart' show MusteriDetailScreen, MusteriFormScreen, TalepFormScreen;
import '../screens/toplu_mesaj_screen.dart';
import '../widgets.dart';
import 'kabuk.dart';
import 'ortak.dart';
import 'portfoy.dart' show eslesenMulkSatiri;
import 'ag/ag_ui.dart';
import 'ag/ag_motor.dart';

const _asamaRenk = {
  'aday': Color(0xFF94A3B8),
  'gosterim': Color(0xFF60A5FA),
  'pazarlik': Color(0xFFFACC15),
  'kapanis': Color(0xFF34D399),
  'kayip': Color(0xFFFB7185),
};

/// Müşterinin son gösterim geri bildirimi (sıcak / ılık / soğuk), yoksa boş.
String sonIlgi(AppState s, int? id) {
  final l = [
    for (final r in s.randevular)
      if (r.musteriId == id && r.ilgi.isNotEmpty) r,
  ]..sort((a, b) => b.baslangic.compareTo(a.baslangic));
  return l.isEmpty ? '' : l.first.ilgi;
}

Widget ilgiRozeti(String ilgi) => switch (ilgi) {
  'sicak' => Rozet(L.t('ilgi.sicak'), const Color(0x33EF4444), const Color(0xFFFCA5A5)),
  'ilik' => Rozet(L.t('ilgi.ilik'), const Color(0x33F59E0B), const Color(0xFFFDE68A)),
  'soguk' => Rozet(L.t('ilgi.soguk'), const Color(0x333B82F6), const Color(0xFFBFDBFE)),
  _ => const SizedBox.shrink(),
};

/// Talebin kısa özeti: "Kadıköy 3+1 · 10–13 M ₺".
String talepOzeti(AppState s, Musteri k) {
  final t = s.taleplerOf(k.id!);
  if (t.isEmpty) return '';
  final x = t.first;
  final p = <String>[
    if (x.ilce.isNotEmpty) x.ilce,
    if (x.odaMin > 0) '${x.odaMin}+',
    if ((x.butceMin ?? 0) > 0 || (x.butceMax ?? 0) > 0)
      [if ((x.butceMin ?? 0) > 0) kisaTl(x.butceMin!), if ((x.butceMax ?? 0) > 0) kisaTl(x.butceMax!)].join('–'),
  ];
  return p.join(' · ');
}

/// Masaüstü müşteriler: satış hattı (sürükle-bırak) ve sağda seçili müşteri.
class MMusteriler extends StatefulWidget {
  const MMusteriler({super.key});
  @override
  State<MMusteriler> createState() => _MMusterilerState();
}

class _MMusterilerState extends State<MMusteriler> {
  String _filtre = 'tumu';
  int _gorunum = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final simdi = DateTime.now();
    final takip = s.takipEdilecekler(simdi).map((k) => k.id).toSet();
    final tumu = s.musteriler;
    final ag = context.watch<AgMotor>();
    final liste = [
      for (final k in tumu)
        if (switch (_filtre) {
          'tumu' => true,
          'takip' => takip.contains(k.id),
          'benim' => ag.sorumlu('musteri', k.id) == ag.ben,
          'atanmamis' => ag.sorumlu('musteri', k.id) == null,
          _ => k.tur == _filtre,
        })
          k,
    ];
    final bekleyen = tumu.where((k) => k.id != null && s.eslesmelerMusteri(k.id!).isNotEmpty).length;
    return ValueListenableBuilder<int?>(
      valueListenable: MasaustuSecim.musteri,
      builder: (context, seciliId, _) {
        final secili = s.musteriById(seciliId) ?? (liste.isNotEmpty ? liste.first : null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SayfaBasligi(
              L.t('main.musteriler'),
              alt: L.t('masaustu.musteri_ozet', {
                'n': tumu.length,
                'e': bekleyen,
                't': takip.length,
                'g': AppState.takipGun,
              }),
              orta: [
                Cip(
                  '${L.t('masaustu.tumu')} ${tumu.length}',
                  secili: _filtre == 'tumu',
                  onTap: () => setState(() => _filtre = 'tumu'),
                ),
                for (final e in musteriTurleri.entries)
                  Cip(
                    '${e.value} ${tumu.where((k) => k.tur == e.key).length}',
                    secili: _filtre == e.key,
                    onTap: () => setState(() => _filtre = e.key),
                  ),
                Cip(
                  '${L.t('masaustu.arama_zamani')} ${takip.length}',
                  secili: _filtre == 'takip',
                  onTap: () => setState(() => _filtre = 'takip'),
                ),
                if (ag.ofis) ...[
                  Cip(
                    '${L.t('ag.benimkiler')} ${tumu.where((k) => ag.sorumlu('musteri', k.id) == ag.ben).length}',
                    secili: _filtre == 'benim',
                    onTap: () => setState(() => _filtre = 'benim'),
                  ),
                  Cip(
                    '${L.t('ag.atanmamis')} ${tumu.where((k) => ag.sorumlu('musteri', k.id) == null).length}',
                    secili: _filtre == 'atanmamis',
                    onTap: () => setState(() => _filtre = 'atanmamis'),
                  ),
                ],
              ],
              sag: [
                Bolmeli(
                  secenekler: [L.t('masaustu.satis_hatti'), L.t('masaustu.liste')],
                  secili: _gorunum,
                  onSec: (i) => setState(() => _gorunum = i),
                ),
                if (AgMotor.ornek.yetkili('toplu_mesaj'))
                  CizgiDugme(L.t('toplu.baslik'), onTap: () => masaustuAc(context, const TopluMesajScreen())),
                AltinDugme(
                  '+ ${L.t('arac.yeni_musteri')}',
                  onTap: () => masaustuAc(context, const MusteriFormScreen()),
                ),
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
                      padding: const EdgeInsets.all(12),
                      child:
                          liste.isEmpty
                              ? Bosluk(L.t('masaustu.musteri_yok'), ikon: Icons.groups_outlined)
                              : _gorunum == 0
                              ? _Hat(liste: liste, seciliId: secili?.id)
                              : _Liste(liste: liste, seciliId: secili?.id),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 8,
                    child: Panel(
                      vurgu: true,
                      padding: const EdgeInsets.all(16),
                      child:
                          secili == null
                              ? Bosluk(L.t('masaustu.musteri_sec'), ikon: Icons.touch_app_outlined)
                              : _Ayrinti(key: ValueKey(secili.id), k: secili),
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

class _Hat extends StatelessWidget {
  const _Hat({required this.liste, required this.seciliId});
  final List<Musteri> liste;
  final int? seciliId;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    const asamaSira = ['aday', 'gosterim', 'pazarlik', 'kapanis'];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in asamaSira)
          Expanded(
            child: DragTarget<int>(
              onWillAcceptWithDetails: (d) => s.musteriById(d.data)?.asama != a,
              onAcceptWithDetails: (d) {
                final k = s.musteriById(d.data);
                if (k != null) s.setAsama(k, a);
              },
              builder: (context, aday, _) {
                final bunlar = [
                  for (final k in liste)
                    if ((k.asama == 'kayip' ? 'aday' : k.asama) == a) k,
                ];
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: aday.isNotEmpty ? const Color(0x1AE9B94E) : Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: aday.isNotEmpty ? MR.altin : const Color(0x0FFFFFFF)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: _asamaRenk[a], shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              asamalar[a] ?? a,
                              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 14),
                            ),
                          ),
                          Text('${bunlar.length}', style: const TextStyle(color: MR.soluk, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final k in bunlar)
                              Draggable<int>(
                                data: k.id,
                                feedback: Material(
                                  color: Colors.transparent,
                                  child: SizedBox(width: 220, child: _Kart(k: k, secili: true)),
                                ),
                                childWhenDragging: Opacity(opacity: 0.35, child: _Kart(k: k, secili: false)),
                                child: _Kart(k: k, secili: k.id == seciliId),
                              ),
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0x1FFFFFFF)),
                              ),
                              child: Text(
                                L.t('masaustu.karti_surukle'),
                                style: const TextStyle(color: MR.etiket, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _Kart extends StatelessWidget {
  const _Kart({required this.k, required this.secili});
  final Musteri k;
  final bool secili;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final ozet = talepOzeti(s, k);
    final ilgi = sonIlgi(s, k.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: secili ? const Color(0xFF1A3157) : Colors.white.withValues(alpha: 0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: secili ? MR.altin : const Color(0x14FFFFFF)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => MasaustuSecim.musteri.value = k.id,
          onDoubleTap: () => masaustuAc(context, MusteriDetailScreen(id: k.id!)),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Avatar(k.ad, boyut: 30, anahtar: k.id),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        k.ad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 13.5),
                      ),
                    ),
                    ilgiRozeti(ilgi),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [musteriTurleri[k.tur] ?? k.tur, if (ozet.isNotEmpty) ozet].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: MR.ikincil),
                ),
                if (k.kaynak.isNotEmpty)
                  Text(
                    '${L.t('masaustu.kaynak')}: ${k.kaynak}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: MR.soluk),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Liste extends StatelessWidget {
  const _Liste({required this.liste, required this.seciliId});
  final List<Musteri> liste;
  final int? seciliId;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    const bs = TextStyle(fontSize: 11.5, color: MR.soluk, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    Widget h(String t, int f, {TextStyle? stil}) => Expanded(
      flex: f,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          t,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: stil ?? const TextStyle(fontSize: 13, color: MR.ikincil),
        ),
      ),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Row(
            children: [
              h(L.t('masaustu.ad').toUpperCase(), 5, stil: bs),
              h(L.t('masaustu.tur').toUpperCase(), 2, stil: bs),
              h(L.t('masaustu.asama').toUpperCase(), 2, stil: bs),
              h(L.t('masaustu.telefon').toUpperCase(), 3, stil: bs),
              h(L.t('masaustu.talep').toUpperCase(), 4, stil: bs),
              h(L.t('masaustu.son_temas').toUpperCase(), 3, stil: bs),
            ],
          ),
        ),
        const Divider(height: 1, color: MR.cizgi),
        Expanded(
          child: ListView.builder(
            itemCount: liste.length,
            itemExtent: 48,
            itemBuilder: (context, i) {
              final k = liste[i];
              final son = s.sonTemas[k.id];
              return Material(
                color: k.id == seciliId ? Colors.white.withValues(alpha: 0.07) : Colors.transparent,
                child: InkWell(
                  onTap: () => MasaustuSecim.musteri.value = k.id,
                  onDoubleTap: () => masaustuAc(context, MusteriDetailScreen(id: k.id!)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: MR.cizgi))),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Row(
                            children: [
                              Avatar(k.ad, boyut: 28, anahtar: k.id),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  k.ad,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        h(musteriTurleri[k.tur] ?? k.tur, 2),
                        h(asamalar[k.asama] ?? k.asama, 2),
                        h(k.telefon, 3),
                        h(talepOzeti(s, k), 4),
                        h(son == null ? '—' : tarihKisa(son), 3),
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
  }
}

class _Ayrinti extends StatelessWidget {
  const _Ayrinti({super.key, required this.k});
  final Musteri k;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final talepler = s.taleplerOf(k.id!);
    final t = talepler.isEmpty ? null : talepler.first;
    final eslesmeler = s.eslesmelerMusteri(k.id!);
    final simdi = DateTime.now();
    final hatirlatici = [
      for (final h in s.hatirlaticilar)
        if (h.musteriId == k.id && !h.yapildi) h,
    ]..sort((a, b) => a.zaman.compareTo(b.zaman));
    final randevular = [
      for (final r in s.randevular)
        if (r.musteriId == k.id) r,
    ]..sort((a, b) => b.baslangic.compareTo(a.baslangic));
    Widget bolum(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(fontSize: 12, letterSpacing: 1.4, color: MR.altin, fontWeight: FontWeight.w800),
      ),
    );
    String butce(Talep x) {
      final a = x.butceMin ?? 0, b = x.butceMax ?? 0;
      if (a <= 0 && b <= 0) return '—';
      return [if (a > 0) kisaTl(a), if (b > 0) kisaTl(b)].join('–');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: MR.altin),
              child: Avatar(k.ad, boyut: 60, anahtar: k.id),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    k.ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  SolukYazi(
                    [
                      musteriTurleri[k.tur] ?? k.tur,
                      if (k.telefon.isNotEmpty) k.telefon,
                      asamalar[k.asama] ?? k.asama,
                    ].join(' · '),
                    boyut: 12.5,
                    renk: MR.ikincil,
                  ),
                ],
              ),
            ),
            ilgiRozeti(sonIlgi(s, k.id)),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AltinDugme(
              L.t('masaustu.ara'),
              onTap: k.telefon.isEmpty ? null : () => openUri(context, Uri(scheme: 'tel', path: k.telefon)),
            ),
            CizgiDugme(
              'WhatsApp',
              onTap:
                  k.telefon.isEmpty ? null : () => openUri(context, Uri.parse('https://wa.me/${waNumber(k.telefon)}')),
            ),
            CizgiDugme(
              L.t('masaustu.duzenle'),
              onTap: () => kilitliAc(context, 'musteri', k.id, MusteriFormScreen(musteri: k)),
            ),
            CizgiDugme(L.t('masaustu.tum_ayrinti'), onTap: () => masaustuAc(context, MusteriDetailScreen(id: k.id!))),
            SorumluSecici(tablo: 'musteri', kayit: k.id, kayitAdi: k.ad),
          ],
        ),
        const SizedBox(height: 14),
        KilitSeridi(tablo: 'musteri', id: k.id),
        Expanded(
          child: ListView(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => masaustuAc(context, TalepFormScreen(musteriId: k.id!, talep: t)),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      t == null
                          ? Row(
                            children: [
                              const Icon(Icons.add_rounded, color: MR.altin),
                              const SizedBox(width: 8),
                              Text(L.t('masaustu.talep_ekle'), style: const TextStyle(color: MR.ikincil)),
                            ],
                          )
                          : Row(
                            children: [
                              Expanded(child: _Kv(L.t('masaustu.butce'), butce(t))),
                              Expanded(child: _Kv(L.t('masaustu.ilce'), t.ilce.isEmpty ? '—' : t.ilce)),
                              Expanded(child: _Kv(L.t('masaustu.oda'), t.odaMin > 0 ? '${t.odaMin}+' : '—')),
                              Expanded(
                                child: _Kv(
                                  L.t('masaustu.alan'),
                                  t.m2Min > 0 ? '${t.m2Min.toStringAsFixed(0)} m²+' : '—',
                                ),
                              ),
                            ],
                          ),
                ),
              ),
              bolum(L.t('masaustu.uyan_mulkler')),
              if (eslesmeler.isEmpty)
                SolukYazi(L.t('masaustu.eslesme_yok'))
              else
                for (final r in eslesmeler.take(6)) eslesenMulkSatiri(context, s, r.mulk, k, r.score),
              if (context.watch<AgMotor>().ofis) ...[
                bolum(L.t('ag.dosyalar')),
                KayitDosyalari(tablo: 'musteri', kayit: k.id!),
                bolum(L.t('ag.kim_ne_yapti')),
                KayitGecmisi(tablo: 'musteri', kayit: k.id!),
              ],
              bolum(L.t('masaustu.gecmis')),
              FutureBuilder<List<Aktivite>>(
                future: s.aktiviteOf(k.id!),
                builder: (context, snap) {
                  final olaylar = <(DateTime, String, String, Color)>[
                    for (final r in randevular)
                      (
                        r.baslangic,
                        r.gorunenBaslik,
                        [
                          if (r.ilgi.isNotEmpty) L.t('ilgi.${r.ilgi}'),
                          r.geriNot,
                        ].where((e) => e.isNotEmpty).join(' · '),
                        r.turBilgi.renk,
                      ),
                    for (final a in snap.data ?? const <Aktivite>[])
                      (a.tarih, L.t('customers.${a.tur}'), a.not, const Color(0xFF94A3B8)),
                    (k.olusturma, L.t('masaustu.kayit'), k.kaynak, MR.yesil),
                  ]..sort((a, b) => b.$1.compareTo(a.$1));
                  return Column(
                    children: [
                      for (final o in olaylar.take(10))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 5),
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(color: o.$4, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: o.$2,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                              fontSize: 13,
                                            ),
                                          ),
                                          TextSpan(
                                            text: ' · ${fmtDate(o.$1)}',
                                            style: const TextStyle(color: MR.soluk, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (o.$3.isNotEmpty) SolukYazi(o.$3, boyut: 12, renk: MR.ikincil),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        if (hatirlatici.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x1AE9B94E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x59E9B94E)),
            ),
            child: Text(
              '${L.t('masaustu.hatirlatici')}: ${hatirlatici.first.zaman.isBefore(simdi) ? '⚠ ' : ''}${fmtDateTime(hatirlatici.first.zaman)} · ${hatirlatici.first.metin}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFF6D88A), fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}

class _Kv extends StatelessWidget {
  const _Kv(this.e, this.d);
  final String e, d;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(e, style: const TextStyle(fontSize: 11.5, color: MR.soluk)),
      Text(
        d,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.white),
      ),
    ],
  );
}
