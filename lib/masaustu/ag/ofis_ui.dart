import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../l10n.dart';
import '../../models.dart';
import '../../widgets.dart';
import '../gelir.dart' show Komisyon;
import '../ortak.dart';
import 'ag_motor.dart';
import 'prim.dart';

/// Ondalık her dilde virgülle yazılır: parseNum noktayı binlik ayırıcı sayabiliyor (33.333).
String _oranYaz(double v) => v == 0 ? '' : v.toStringAsFixed(4).replaceAll(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

/// Yazı kutularının denetleyicilerini pencere tamamen kapanınca bırakır. showDialog'dan hemen sonra
/// bırakılırsa kapanma animasyonu sürerken kutular bırakılmış denetleyiciyi kullanıp hata verir.
class _KapanincaBirak extends StatefulWidget {
  const _KapanincaBirak({required this.birak, required this.child});
  final VoidCallback birak;
  final Widget child;
  @override
  State<_KapanincaBirak> createState() => _KapanincaBirakState();
}

class _KapanincaBirakState extends State<_KapanincaBirak> {
  @override
  void dispose() {
    widget.birak();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Yüzde (hizmet bedelinden) ya da bindelik (satış fiyatından) seçimi.
class _OranTuru extends StatelessWidget {
  const _OranTuru({super.key, required this.binde, required this.onSec});
  final bool binde;
  final ValueChanged<bool> onSec;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<bool>(
    initialValue: binde,
    isExpanded: true,
    items: [
      DropdownMenuItem(value: false, child: Text(L.t('prim.bedelden'), overflow: TextOverflow.ellipsis)),
      DropdownMenuItem(value: true, child: Text(L.t('prim.fiyattan'), overflow: TextOverflow.ellipsis)),
    ],
    onChanged: (v) => onSec(v ?? false),
  );
}

/// Prim penceresinde bir tarafın girişleri (alıcı ya da satıcı).
class _Taraf {
  _Taraf(this.kim, double bedel, PrimOrani o)
    : bedel = TextEditingController(text: _oranYaz(bedel)),
      oran = TextEditingController(text: _oranYaz(o.oran)),
      binde = o.binde;
  String kim;
  bool binde;
  final TextEditingController bedel, oran;

  static double? _oku(TextEditingController c) => c.text.trim().isEmpty ? 0 : parseNum(c.text);
  double? get bedelDeger => _oku(bedel);
  double? get oranDeger => _oku(oran);

  void sec(String k, PrimOrani? sabit) {
    kim = k;
    oran.text = _oranYaz(sabit?.oran ?? 0);
    binde = sabit?.binde ?? false;
  }

  void kapat() {
    bedel.dispose();
    oran.dispose();
  }
}

/// Kapanan işte prim hesabı: alıcının ve satıcının danışmanı ayrı seçilir, her biri kendi tarafının
/// hizmet bedelinden anlaştığı oranda alır; kalan ofisin.
Future<void> primPenceresi(BuildContext context, Komisyon kom, Mulk m) async {
  final ag = AgMotor.ornek;
  final kisiler = {'': L.t('ofis.ofis_payi'), ag.ben: ag.benAd, ...ag.adlar};
  final kira = AgMotor.kiralama(m);
  final fiyat = m.kapanisFiyat ?? 0;
  final eski = ag.primler[m.id], eskiPay = ag.komisyonlar[m.id];
  PrimOrani sabit(String k) => ag.primOranlari[k]?.oran ?? const PrimOrani(0);

  late final _Taraf alici, satici;
  if (eski != null) {
    alici = _Taraf(eski.alici, eski.aliciBedel, eski.aliciOran);
    satici = _Taraf(eski.satici, eski.saticiBedel, eski.saticiOran);
  } else {
    final sahip = ag.kimin('mulk', m.id);
    final bedel = kira ? kom.kiraAy : kom.oran;
    // Kiralamada bedel, gelir ayarı "iki taraf" değilse yalnızca kiracıdan alınır.
    final saticiBedel = kira && kom.taraf != 2 ? 0.0 : bedel;
    // Eski paylaşım toplam komisyonun yüzdesiydi; aynı tutarı verecek orana çevrilir.
    PrimOrani cevir(String kim, double? pay, double b) {
      if (pay == null) return sabit(kim);
      final taraf = kira ? fiyat * b : fiyat * b / 100;
      return PrimOrani(taraf <= 0 ? 0 : (kom.tutar(m) * pay / taraf).clamp(0, 100).toDouble());
    }

    final a = eskiPay?.satan ?? sahip, s = eskiPay?.getiren ?? sahip;
    alici = _Taraf(a, bedel, cevir(a, eskiPay?.satanPay, bedel));
    satici = _Taraf(s, saticiBedel, cevir(s, eskiPay?.getirenPay, saticiBedel));
  }

  Prim? oku() {
    final ab = alici.bedelDeger, sb = satici.bedelDeger, ao = alici.oranDeger, so = satici.oranDeger;
    if (ab == null || sb == null || ao == null || so == null) return null;
    if ([ab, sb, ao, so].any((v) => v < 0)) return null;
    return Prim(
      alici: alici.kim,
      satici: satici.kim,
      aliciBedel: ab,
      saticiBedel: sb,
      aliciOran: PrimOrani(ao, binde: alici.binde),
      saticiOran: PrimOrani(so, binde: satici.binde),
    );
  }

  await showDialog<void>(
    context: context,
    builder:
        (ctx) => _KapanincaBirak(
          birak: () {
            alici.kapat();
            satici.kapat();
          },
          child: StatefulBuilder(
            builder: (ctx, yenile) {
              final p = oku();
              final h = p?.hesapla(fiyat, kira: kira);
              final anlasma = m.komisyonAnlasma;
              Widget blok(String ad, _Taraf t, double bedelTl, double primTl, String anahtar) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Theme.of(ctx).dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(ad, style: const TextStyle(fontWeight: FontWeight.w800))),
                        SizedBox(
                          width: 230,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('prim-$anahtar-kim'),
                            initialValue: kisiler.containsKey(t.kim) ? t.kim : '',
                            isExpanded: true,
                            decoration: InputDecoration(labelText: L.t('ag.danisman')),
                            items: [
                              for (final e in kisiler.entries)
                                DropdownMenuItem(value: e.key, child: Text(e.value.isEmpty ? e.key : e.value)),
                            ],
                            onChanged: (v) => yenile(() => t.sec(v ?? '', ag.primOranlari[v]?.oran)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 130,
                          child: TextField(
                            key: ValueKey('prim-$anahtar-bedel'),
                            controller: t.bedel,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: L.t('prim.bedel'),
                              suffixText: kira ? L.t('prim.ay') : '%',
                            ),
                            onChanged: (_) => yenile(() {}),
                          ),
                        ),
                        const Spacer(),
                        Text(tl(bedelTl)),
                      ],
                    ),
                    if (t.kim.isNotEmpty) const SizedBox(height: 10),
                    if (t.kim.isNotEmpty)
                      Row(
                        children: [
                          SizedBox(
                            width: 130,
                            child: TextField(
                              key: ValueKey('prim-$anahtar-oran'),
                              controller: t.oran,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(labelText: L.t('prim.prim'), suffixText: t.binde ? '‰' : '%'),
                              onChanged: (_) => yenile(() {}),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _OranTuru(
                              key: ValueKey('prim-$anahtar-tur-${t.kim}-${t.binde}'),
                              binde: t.binde,
                              onSec: (v) => yenile(() => t.binde = v),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(tl(primTl), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                  ],
                ),
              );
              Widget ozet(String ad, double v, {bool hata = false}) => Row(
                children: [
                  Expanded(child: Text(ad)),
                  Text(tl(v), style: TextStyle(fontWeight: FontWeight.w800, color: hata ? Colors.red : null)),
                ],
              );
              // Kuruş farkı yuvarlamadan gelebilir.
              final eksi = h != null && h.ofis < -0.5;
              return AlertDialog(
                title: Text('${L.t('prim.baslik')} · ${m.baslik}'),
                content: SizedBox(
                  width: 560,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        blok(
                          L.t(kira ? 'prim.kiraci_taraf' : 'prim.alici_taraf'),
                          alici,
                          h?.aliciBedel ?? 0,
                          h?.aliciPrim ?? 0,
                          'alici',
                        ),
                        blok(
                          L.t(kira ? 'prim.sahip_taraf' : 'prim.satici_taraf'),
                          satici,
                          h?.saticiBedel ?? 0,
                          h?.saticiPrim ?? 0,
                          'satici',
                        ),
                        if (p?.tekBindelik ?? false)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(L.t('prim.ayni_kisi'), style: const TextStyle(fontSize: 12)),
                          ),
                        ozet(L.t('prim.toplam_bedel'), h?.toplam ?? 0),
                        ozet(L.t('ofis.ofis_payi'), h?.ofis ?? 0, hata: eksi),
                        if (h != null && anlasma != null && (anlasma - h.toplam).abs() > 0.5)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              L.t('prim.anlasma_degisir', {'eski': tl(anlasma), 'yeni': tl(h.toplam)}),
                              style: const TextStyle(fontSize: 12, color: Colors.orange),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('ofis.vazgec'))),
                  FilledButton(
                    key: const ValueKey('prim-kaydet'),
                    onPressed:
                        p == null || h == null || eksi
                            ? null
                            : () async {
                              await ag.primKaydet(m.id!, p);
                              // Gelir sayfasındaki anlaşılan bedel de iki tarafın toplamı olur.
                              if ((kom.tutar(m) - h.toplam).abs() > 0.5) {
                                await kom.s.saveMulk(Mulk.fromMap(m.toMap())..komisyonAnlasma = h.toplam);
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                    child: Text(L.t('ag.kaydet')),
                  ),
                ],
              );
            },
          ),
        ),
  );
}

/// Kişinin bu ayki hedefi ve ilerlemesi (hedef yoksa boş).
class HedefSatiri extends StatelessWidget {
  const HedefSatiri({super.key, required this.kullanici});
  final String kullanici;
  @override
  Widget build(BuildContext context) {
    final ag = context.watch<AgMotor>();
    final ay = DateTime.now();
    final h = ag.hedef(kullanici, ay);
    if (h == null) return const SizedBox.shrink();
    final i = ag.ayIlerleme(kullanici, ay);
    Widget cubuk(String etiket, int v, int hedef, Color renk) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(etiket, style: const TextStyle(color: MR.soluk, fontSize: 11)),
              const Spacer(),
              Text('$v/$hedef', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: hedef <= 0 ? 0 : (v / hedef).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.07),
              color: renk,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 34),
      child: Row(
        children: [
          if (h.portfoy > 0) cubuk(L.t('main.portfoy'), i.portfoy, h.portfoy, MR.yesil),
          if (h.portfoy > 0 && h.satis > 0) const SizedBox(width: 14),
          if (h.satis > 0) cubuk(L.t('ag.satis'), i.satis, h.satis, MR.altin),
        ],
      ),
    );
  }
}

/// Yönetici: kişinin bu ayki hedefini ve sabit prim oranını belirler.
Future<void> hedefPenceresi(BuildContext context, String kullanici) async {
  final ag = AgMotor.ornek;
  final ay = DateTime.now();
  final h = ag.hedef(kullanici, ay);
  final p = TextEditingController(text: '${h?.portfoy ?? 0}');
  final s = TextEditingController(text: '${h?.satis ?? 0}');
  final sabit = ag.primOranlari[kullanici]?.oran;
  final o = TextEditingController(text: _oranYaz(sabit?.oran ?? 0));
  var binde = sabit?.binde ?? false;
  await showDialog<void>(
    context: context,
    builder:
        (ctx) => _KapanincaBirak(
          birak: () {
            p.dispose();
            s.dispose();
            o.dispose();
          },
          child: AlertDialog(
            title: Text(
              L.t('ofis.hedef_baslik', {'ad': ag.ad(kullanici), 'ay': DateFormat('MMMM y', L.intlYerel).format(ay)}),
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: p,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: L.t('ofis.hedef_portfoy')),
                  ),
                  TextField(
                    controller: s,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: L.t('ofis.hedef_satis')),
                  ),
                  StatefulBuilder(
                    builder:
                        (ctx, yenile) => Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey('prim-sabit'),
                                controller: o,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(
                                  labelText: L.t('prim.sabit_oran'),
                                  suffixText: binde ? '‰' : '%',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: _OranTuru(binde: binde, onSec: (v) => yenile(() => binde = v))),
                          ],
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(L.t('prim.sabit_alt'), style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('ofis.vazgec'))),
              FilledButton(
                onPressed: () async {
                  final oran = o.text.trim().isEmpty ? 0.0 : parseNum(o.text);
                  if (oran == null || oran < 0 || (!binde && oran > 100)) return;
                  await ag.hedefKaydet(kullanici, ay, int.tryParse(p.text) ?? 0, int.tryParse(s.text) ?? 0);
                  if (oran != (sabit?.oran ?? 0) || binde != (sabit?.binde ?? false)) {
                    await ag.primOraniKaydet(kullanici, PrimOrani(oran, binde: binde));
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(L.t('ag.kaydet')),
              ),
            ],
          ),
        ),
  );
}

/// Mülk ayrıntısında: anahtar kimde, kaç gündür; al / ofise teslim et ve son hareketler.
class AnahtarSatiri extends StatelessWidget {
  const AnahtarSatiri({super.key, required this.mulk});
  final int? mulk;
  @override
  Widget build(BuildContext context) {
    final ag = context.watch<AgMotor>();
    if (!ag.ofis || mulk == null) return const SizedBox.shrink();
    final kimde = ag.anahtarKimde(mulk);
    final gecmis = (ag.anahtarlar[mulk] ?? const []).take(3).toList();
    final f = DateFormat('d MMM HH:mm', L.intlYerel);
    String gun(DateTime z) {
      final g = DateTime.now().difference(z).inDays;
      return g == 0 ? L.t('ofis.bugun') : L.t('ofis.n_gundur', {'n': g});
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(Icons.key_rounded, color: kimde == null ? MR.soluk : const Color(0xFFFDE68A), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: [
                for (final e in gecmis) '${f.format(e.zaman)} · ${ag.ad(e.kim)} · ${L.t('ofis.anahtar_${e.islem}')}',
              ].join('\n'),
              child: Text(
                kimde == null
                    ? L.t('ofis.anahtar_ofiste')
                    : L.t('ofis.anahtar_kimde', {'ad': ag.ad(kimde.kim), 'sure': gun(kimde.zaman)}),
                style: TextStyle(
                  color: kimde == null ? MR.ikincil : const Color(0xFFFDE68A),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          if (kimde?.kim != ag.ben)
            TextButton(
              onPressed: () => ag.anahtarIslem(mulk!, 'aldi'),
              child: Text(
                L.t('ofis.anahtari_aldim'),
                style: const TextStyle(color: MR.altin, fontWeight: FontWeight.w800),
              ),
            ),
          if (kimde != null)
            TextButton(
              onPressed: () => ag.anahtarIslem(mulk!, 'teslim'),
              child: Text(
                L.t('ofis.teslim_edildi'),
                style: const TextStyle(color: MR.ikincil, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
